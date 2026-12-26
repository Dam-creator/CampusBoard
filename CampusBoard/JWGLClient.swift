import Foundation

enum JWGLError: LocalizedError {
    case expired, credentialsRejected(String?), login(String?), response(String?), keychain
    var errorDescription: String? {
        switch self {
        case .expired: "登录已过期，请重新登录。"
        case .credentialsRejected(let detail):
            if let detail, !detail.isEmpty { "已保存的教务密码失效：\(detail)" }
            else { "教务密码已变更，请重新登录。" }
        case .login(let detail):
            if let detail, !detail.isEmpty { "登录未成功：\(detail)" }
            else { "登录未成功，请核对学号与独立教务密码。" }
        case .response(let detail):
            if let detail, !detail.isEmpty { "教务返回异常：\(detail)" }
            else { "教务数据暂不可用，请稍后重试。" }
        case .keychain: "无法更新本机钥匙串，请解锁后重试。"
        }
    }
}

private final class DirectOnly:NSObject,URLSessionTaskDelegate {
    static let shared = DirectOnly()
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

struct ExamFetchResult {
    let exams: [Exam]
    let diagnostic: String
}

actor JWGLClient {
    private static let sharedSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.waitsForConnectivity = false
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 25
        return URLSession(configuration: cfg)
    }()
    private let session: URLSession
    private var account: JWGLAccount?
    private let persist: (JWGLAccount) throws -> Void
    init(account:JWGLAccount? = nil, session:URLSession? = nil, persist:@escaping (JWGLAccount)throws -> Void = KeychainHelper.save) {
        self.account = account; self.session = session ?? Self.sharedSession; self.persist = persist
    }

    func hasSavedPassword() -> Bool {
        guard let pwd = account?.password else { return false }
        return !pwd.isEmpty
    }

    private struct Envelope {
        let httpStatus: Int
        let code: String
        let msg: String
        let data: Any
    }

    private static func looksLikeAuthFailure(code: String, msg: String) -> Bool {
        if ["401", "403", "-1", "-2"].contains(code) { return true }
        let low = msg.lowercased()
        let hints = ["token", "过期", "失效", "超时", "未登录", "重新登录", "请登录", "认证", "无权", "expired", "unauth", "login"]
        return hints.contains { low.contains($0) }
    }

    private func postEnvelope(_ path:String,_ params:[String:String],token:String? = nil) async throws -> Envelope {
        let origin = "https://jwglweixin.bupt.edu.cn"
        var c = URLComponents(string:origin + "/bjyddx/" + path)!
        if !params.isEmpty {
            c.queryItems = params.map { URLQueryItem(name:$0.key,value:$0.value) }
            c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        }
        guard let url = c.url else { throw JWGLError.response(nil) }
        var req = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        req.httpMethod = "POST"
        req.httpShouldHandleCookies = false
        req.allHTTPHeaderFields = ["Accept":"application/json, text/plain, */*","Origin":origin,"Referer":origin + "/"]
        if let token, !token.isEmpty {
            req.setValue(token,forHTTPHeaderField:"token")
        }
        let (data,response) = try await session.data(for:req,delegate:DirectOnly.shared)
        guard let http = response as? HTTPURLResponse else { throw JWGLError.response(nil) }
        if http.statusCode == 401 || http.statusCode == 403 { throw JWGLError.expired }
        if (300..<400).contains(http.statusCode) { throw JWGLError.expired }
        guard (200..<300).contains(http.statusCode) else { throw JWGLError.response("HTTP \(http.statusCode)") }
        guard !data.isEmpty else { throw JWGLError.expired }
        guard let rawJson = try? JSONSerialization.jsonObject(with:data) else {
            // BUPT portal frequently returns an HTML login page with HTTP 200 when a token silently expires.
            if let text = String(data: data, encoding: .utf8)?.lowercased(),
               text.contains("<html") || text.contains("login") || text.contains("cas") {
                throw JWGLError.expired
            }
            throw JWGLError.response("返回无法解析")
        }
        // Support both standard {"code":..., "data":...} envelope and bare array/dict responses
        if let list = rawJson as? [Any] {
            return Envelope(httpStatus: http.statusCode, code: "1", msg: "", data: list)
        }
        guard let json = rawJson as? JWGLRow else { throw JWGLError.response(nil) }
        let code = json.field("code","status")
        let serverMsg = json.field("Msg","msg","message")
        let cleaned = serverMsg.isEmpty ? nil : String(serverMsg.prefix(80))
        if path == "login" {
            guard code == "1" else { throw JWGLError.login(cleaned) }
            return Envelope(httpStatus: http.statusCode, code: code, msg: serverMsg, data: json["data"] ?? NSNull())
        }
        if Self.looksLikeAuthFailure(code: code, msg: serverMsg) {
            throw JWGLError.expired
        }
        let payload = json["data"] ?? NSNull()
        let hasPayload = !(payload is NSNull) && !((payload as? String)?.isEmpty == true)
        let okCode = code.isEmpty || code == "1" || code == "200" || (code == "0" && hasPayload)
        guard okCode || hasPayload else { throw JWGLError.response(cleaned) }
        return Envelope(httpStatus: http.statusCode, code: code, msg: serverMsg, data: payload)
    }

    private func post(_ path:String,_ params:[String:String],token:String? = nil) async throws -> Any {
        try await postEnvelope(path, params, token: token).data
    }

    func login(userNo:String,password:String) async throws -> JWGLAccount {
        do {
            let data = try await post("login",["userNo":userNo,"pwd":try JWGLCrypto.encrypt(password),"encode":"1"])
            guard let row = data as? JWGLRow, !row.field("token").isEmpty else { throw JWGLError.login(nil) }
            return JWGLAccount(userNo:userNo,token:row.field("token"),studentName:row.field("name"))
        } catch JWGLError.expired { throw JWGLError.login(nil) }
    }

    /// Silently re-authenticates using the saved password in Keychain when BUPT drops the server session
    /// or returns an empty payload. Keeps the password intact unless BUPT explicitly rejects credentials.
    @discardableResult
    func forceRelogin() async throws -> JWGLAccount {
        guard let old = account, let password = old.password, !password.isEmpty else {
            throw JWGLError.expired
        }
        var fresh: JWGLAccount
        do {
            fresh = try await login(userNo: old.userNo, password: password)
        } catch JWGLError.login(let detail) {
            throw JWGLError.credentialsRejected(detail)
        }
        fresh.password = password
        try persist(fresh)
        account = fresh
        return fresh
    }

    private func requestEnvelope(_ path:String,_ params:[String:String] = [:]) async throws -> Envelope {
        guard let old = account else { throw JWGLError.expired }
        // If token is already empty but password is saved, silently re-login immediately.
        if old.token.isEmpty, old.password?.isEmpty == false {
            let fresh = try await forceRelogin()
            return try await postEnvelope(path, params, token: fresh.token)
        }
        do {
            return try await postEnvelope(path, params, token: old.token)
        } catch JWGLError.expired {
            let fresh = try await forceRelogin()
            return try await postEnvelope(path, params, token: fresh.token)
        } catch JWGLError.response(let detail) {
            // Silent server-side logout often surfaces as an unexpected response envelope.
            guard hasSavedPassword() else { throw JWGLError.response(detail) }
            let fresh = try await forceRelogin()
            return try await postEnvelope(path, params, token: fresh.token)
        }
    }

    private func request(_ path:String,_ params:[String:String] = [:]) async throws -> Any {
        try await requestEnvelope(path, params).data
    }

    private func rows(_ value:Any,_ keys:[String], depth: Int = 0) -> [JWGLRow] {
        guard depth < 4 else { return [] }
        if let str = value as? String,
           let raw = str.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: raw) {
            return rows(parsed, keys, depth: depth + 1)
        }
        if let list = value as? [JWGLRow] {
            if let first = list.first, keys.contains(where: { first[$0] is [Any] }) {
                return list.flatMap { rows($0, keys, depth: depth + 1) }
            }
            return list
        }
        if let anyList = value as? [Any] {
            let dicts = anyList.compactMap { $0 as? JWGLRow }
            if !dicts.isEmpty { return rows(dicts, keys, depth: depth + 1) }
            return []
        }
        if let row = value as? JWGLRow {
            for key in keys {
                if let sub = row[key] {
                    if let list = sub as? [JWGLRow] { return list }
                    if let anyList = sub as? [Any] {
                        let dicts = anyList.compactMap { $0 as? JWGLRow }
                        if !dicts.isEmpty { return dicts }
                    }
                    if sub is JWGLRow || sub is String {
                        let nested = rows(sub, keys, depth: depth + 1)
                        if !nested.isEmpty { return nested }
                    }
                }
            }
            for (_, v) in row {
                if let list = v as? [JWGLRow], !list.isEmpty { return list }
                if let anyList = v as? [Any] {
                    let dicts = anyList.compactMap { $0 as? JWGLRow }
                    if !dicts.isEmpty { return dicts }
                }
            }
            return row.isEmpty ? [] : [row]
        }
        return []
    }
    func currentTerm() async throws -> String {
        let value = try await request("currentTerm")
        let term = (value as? String) ?? rows(value,[]).first?.field("term","xqid","currentTerm","name") ?? ""
        guard !term.isEmpty else { throw JWGLError.response(nil) }
        return term
    }
    func teachingWeeks() async throws -> TeachingWeeks {
        let value = try await request("teachingWeek")
        var result = TeachingWeeks()
        var current = Int((value as? JWGLRow)?.field("currentWeek","current","dqzc") ?? "")
        let list = rows(value,["weeks","list","teachingWeeks"])
        let numbers = list.compactMap { row -> Int? in
            guard let week = Int(row.field("week","zc").filter(\.isNumber)), (1...60).contains(week) else { return nil }
            if ["1","true","yes","是","y"].contains(row.field("isCurrent","current","isCurrentWeek","currentWeek","sfdqz","flag").lowercased()) { current = week }
            return week
        }
        result.current = current.flatMap { (1...60).contains($0) ? $0 : nil } ?? 1
        result.numbers = Set(result.numbers + numbers + [result.current]).sorted()
        return result
    }
    func curriculum(week:Int) async throws -> CurriculumPage {
        let value = try await request("student/curriculum",["week":String(week)])
        let courses = rows(value,["courses","list"]).map(Course.init).filter { !$0.name.isEmpty }
        var dates = [Int:String]()
        for item in rows(value,["date","dates","weekDates"]) {
            let wdStr = item.field("xqid","weekDay","day","xq")
            let wd = Int(wdStr) ?? ["一":1,"二":2,"三":3,"四":4,"五":5,"六":6,"日":7,"天":7][String(wdStr.suffix(1))] ?? 0
            let rq = item.field("mxrq","date","rq","dayDate")
            if (1...7).contains(wd), !rq.isEmpty { dates[wd] = rq }
        }
        return CurriculumPage(courses:courses, dates:dates)
    }
    func exams(term: String = "") async throws -> ExamFetchResult {
        let examKeys = ["list","rows","exams","examList","records","arrangements","examinationArrangement","examinationList","ksap","data","items"]
        var candidates: [(label: String, params: [String:String])] = [("无参", [:])]
        if !term.isEmpty {
            candidates.append(("term", ["term": term]))
            candidates.append(("xnxq", ["xnxq": term]))
            candidates.append(("semester", ["semester": term]))
        }
        var notes = [String]()
        for item in candidates {
            do {
                let env = try await requestEnvelope("student/examinationArrangement", item.params)
                let extracted = rows(env.data, examKeys)
                let parsed = extracted.map(Exam.init).filter { !$0.name.isEmpty }
                let shape: String
                if let arr = env.data as? [Any] { shape = "Array(\(arr.count))" }
                else if let dict = env.data as? JWGLRow { shape = "Dict(\(dict.keys.sorted().prefix(8).joined(separator: ",")))" }
                else { shape = String(describing: type(of: env.data)) }
                let sampleKeys = extracted.first.map { $0.keys.sorted().prefix(10).joined(separator: ",") } ?? "-"
                notes.append("[\(item.label)] HTTP \(env.httpStatus) code=\(env.code.isEmpty ? "-" : env.code) msg=\(env.msg.isEmpty ? "-" : env.msg) shape=\(shape) rows=\(extracted.count) parsed=\(parsed.count) keys=\(sampleKeys)")
                if !parsed.isEmpty {
                    return ExamFetchResult(exams: parsed, diagnostic: notes.joined(separator: "\n"))
                }
            } catch JWGLError.expired {
                throw JWGLError.expired
            } catch JWGLError.credentialsRejected(let d) {
                throw JWGLError.credentialsRejected(d)
            } catch {
                notes.append("[\(item.label)] err=\((error as? JWGLError)?.errorDescription ?? error.localizedDescription)")
            }
        }
        return ExamFetchResult(exams: [], diagnostic: notes.joined(separator: "\n"))
    }
    func grades(term:String) async throws -> [Grade] {
        func parse(_ value:Any) -> [Grade] {
            rows(value,["courses","list","grades","records","scores"]).map(Grade.init).filter { !$0.name.isEmpty }
        }
        if !term.isEmpty {
            do {
                let grades = parse(try await request("student/termGPA",["term":term]))
                if !grades.isEmpty { return grades }
            } catch JWGLError.response { /* Some terms are available only via the unfiltered endpoint. */ }
        }
        let all = parse(try await request("student/termGPA"))
        let matching = all.filter { $0.term == term }
        return matching.isEmpty ? all : matching
    }
}
