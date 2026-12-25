import Foundation
import Combine

@MainActor final class AcademicsStore:ObservableObject {
    @Published private(set) var data = AcademicsData()
    @Published private(set) var userNo = ""
    @Published private(set) var studentName = ""
    @Published private(set) var isDemoMode = false
    @Published private(set) var sessionExpired = false
    @Published private(set) var busy = false
    @Published private(set) var week = 1
    @Published var customTermStart: Date? {
        didSet {
            if let d = customTermStart {
                UserDefaults.standard.set(CampusTime.format(AcademicsData.mondayOfWeek(containing: d), "yyyy-MM-dd"), forKey: "academics.customTermStart")
            } else {
                UserDefaults.standard.removeObject(forKey: "academics.customTermStart")
            }
            data.weeks.current = currentWeek
        }
    }
    @Published var message: String?
    @Published private(set) var examDiagnostic: String?
    private var client = JWGLClient()
    private let cache = URL.applicationSupportDirectory.appendingPathComponent("academics-cache.json")
    private struct Saved:Codable { let owner:String; let data:AcademicsData }
    var active:Bool { isDemoMode || !userNo.isEmpty }
    var currentWeek: Int { data.currentWeekNumber(override: customTermStart) }
    var resolvedTermStart: Date { data.resolvedTermStart(override: customTermStart) }

    init() {
        if let savedStart = UserDefaults.standard.string(forKey: "academics.customTermStart") {
            customTermStart = CampusTime.parse(savedStart)
        }
        guard let account = KeychainHelper.read() else { return }
        attach(account)
        if let bytes = try? Data(contentsOf:cache), let saved = try? JSONDecoder().decode(Saved.self,from:bytes),saved.owner == account.userNo {
            data = saved.data
            data.weeks.current = currentWeek
            week = currentWeek
        }
        sessionExpired = account.token.isEmpty
    }

    func date(forWeek w: Int, weekday: Int) -> Date {
        data.date(forWeek: w, weekday: weekday, override: customTermStart)
    }

    func weekRangeText(_ w: Int) -> String {
        data.weekRangeText(forWeek: w, override: customTermStart)
    }

    func weekMonthLabel(_ w: Int) -> String {
        data.weekMonthLabel(forWeek: w, override: customTermStart)
    }

    func isToday(week w: Int, weekday: Int) -> Bool {
        CampusTime.calendar.isDateInToday(date(forWeek: w, weekday: weekday))
    }

    func jumpToCurrentWeek() async {
        await select(currentWeek)
    }

    func setTermStart(_ date: Date) {
        customTermStart = AcademicsData.mondayOfWeek(containing: date)
        week = currentWeek
    }

    func resetTermStart() {
        customTermStart = nil
        week = currentWeek
    }

    private func attach(_ account:JWGLAccount) {
        userNo = account.userNo; studentName = account.studentName
        client = JWGLClient(account:account)
        sessionExpired = false; isDemoMode = false
    }
    private func store() {
        guard !isDemoMode,!userNo.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at:.applicationSupportDirectory,withIntermediateDirectories:true)
            try JSONEncoder().encode(Saved(owner:userNo,data:data)).write(to:cache,options:[.atomic,.completeFileProtection])
            var file = cache
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        } catch { message = "教务缓存写入失败。" }
    }

    func login(_ number:String,_ password:String,remember:Bool) async -> Bool {
        guard !busy else { return false }
        busy = true; message = nil
        defer { busy = false }
        do {
            var account = try await client.login(userNo:number,password:password)
            if remember { account.password = password }
            try KeychainHelper.save(account)
            if number != userNo || isDemoMode { data = AcademicsData(); week = 1 }
            attach(account); store()
            return true
        } catch { message = (error as? JWGLError)?.errorDescription ?? "无法连接教务，请检查校园网络。"; return false }
    }

    func logout() {
        guard !busy else { return }
        if !isDemoMode {
            do {
                try KeychainHelper.delete()
                if FileManager.default.fileExists(atPath:cache.path) { try FileManager.default.removeItem(at:cache) }
            } catch { message = "本地数据未能清除，请重试。"; return }
        }
        client = JWGLClient(); data = AcademicsData(); userNo = ""; studentName = ""
        isDemoMode = false; sessionExpired = false; week = 1; message = nil
    }

    func refresh() async {
        guard !busy, !isDemoMode, active, !sessionExpired else { return }
        busy = true; message = nil
        defer { busy = false; store() }
        var partialErrors = [String]()
        var term = data.term
        do {
            let fetchedTerm = try await client.currentTerm()
            if !fetchedTerm.isEmpty {
                if !data.term.isEmpty && data.term != fetchedTerm {
                    data = AcademicsData(term: fetchedTerm)
                } else {
                    data.term = fetchedTerm
                }
                term = fetchedTerm
            }
        } catch JWGLError.expired {
            report(JWGLError.expired); return
        } catch {
            partialErrors.append("学期")
        }

        do {
            data.weeks = try await client.teachingWeeks()
        } catch JWGLError.expired {
            report(JWGLError.expired); return
        } catch {
            partialErrors.append("周次")
        }

        let targetWeek = data.currentWeekNumber(override: customTermStart)
        week = targetWeek
        do {
            let page = try await client.curriculum(week: targetWeek)
            data.curriculum[targetWeek] = page.courses
            data.absorbWeekDates(page.dates, forWeek: targetWeek)
            data.weeks.current = data.currentWeekNumber(override: customTermStart)
            if data.weeks.current != targetWeek {
                week = data.weeks.current
                let realPage = try await client.curriculum(week: week)
                data.curriculum[week] = realPage.courses
                data.absorbWeekDates(realPage.dates, forWeek: week)
            }
        } catch JWGLError.expired {
            report(JWGLError.expired); return
        } catch {
            partialErrors.append("课表")
        }

        do {
            let examRes = try await client.exams(term: term)
            examDiagnostic = examRes.diagnostic
            if !examRes.exams.isEmpty || data.exams.isEmpty {
                data.exams = examRes.exams
            }
        } catch JWGLError.expired {
            report(JWGLError.expired); return
        } catch {
            partialErrors.append("考试")
        }

        do {
            data.grades = try await client.grades(term: term)
        } catch JWGLError.expired {
            report(JWGLError.expired); return
        } catch {
            partialErrors.append("成绩")
        }

        if !partialErrors.isEmpty {
            message = "\(partialErrors.joined(separator: "、"))暂未同步成功，其他模块已更新。"
        }
    }

    func refreshExamsOnly() async {
        guard !busy, !isDemoMode, active, !sessionExpired else { return }
        busy = true; message = nil
        defer { busy = false; store() }
        do {
            let res = try await client.exams(term: data.term)
            examDiagnostic = res.diagnostic
            data.exams = res.exams
        } catch { report(error) }
    }
    private func report(_ error:Error) {
        if case JWGLError.expired = error {
            sessionExpired = true
            if var saved = KeychainHelper.read() {
                saved.token = ""; saved.password = nil; try? KeychainHelper.save(saved)
            }
        }
        message = (error as? JWGLError)?.errorDescription ?? "同步中断，已保留本机数据。"
    }

    func select(_ number:Int) async {
        guard !busy, data.weeks.numbers.contains(number) else { return }
        week = number
        guard !isDemoMode,!sessionExpired,active else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            let page = try await client.curriculum(week: number)
            data.curriculum[number] = page.courses
            data.absorbWeekDates(page.dates, forWeek: number)
            data.weeks.current = data.currentWeekNumber(override: customTermStart)
            store()
        }
        catch { report(error) }
    }

    func preview() {
        guard !active,!busy else { return }
        isDemoMode = true; studentName = "邮小北"; userNo = "2026••••"; message = nil
        var demo = AcademicsData(term:"2026–2027 学年 · 秋季")
        demo.termStartMonday = CampusTime.format(AcademicsData.buptAnchorMonday(), "yyyy-MM-dd")
        let cur = demo.currentWeekNumber(override: customTermStart)
        demo.weeks.current = cur
        week = cur
        let names = ["通信原理","数字电路","高等数学","大学物理","数据结构","计算机网络","工程实践"]
        let rooms = ["教三 305","实验楼 201","教二 203","教四 112","教三 401","教一 302","创新基地"]
        let slots = [("08:00","09:35"),("09:50","11:25"),("13:00","14:35"),("14:50","16:25"),("18:30","20:05")]
        for w in 1...20 {
            demo.curriculum[w] = (0..<10).map { i in
                let k = i % 7, slot = (i * 2 + i / 5) % 5
                return Course(["name":names[k],"day":(i % 5)+1,"startSection":slot*2+1,"endSection":slot*2+2,
                  "start":slots[slot].0,"end":slots[slot].1,"location":rooms[k],"teacher":["周老师","林老师","陈老师"][i%3],
                  "weeks":"1–18 周","credit":3,"type":"专业必修","courseNo":"BUPT-10\(k)"])
            }
        }
        for i in 0..<3 {
            let date = Date.now.addingTimeInterval(Double(3+i*4)*86400)
            demo.exams.append(Exam(["name":names[i],"time":CampusTime.format(date,"yyyy-MM-dd")+" 09:00–11:00","place":rooms[i],"seat":12+i,"examType":"期末闭卷"]))
        }
        demo.grades = names.enumerated().map { i,name in Grade(["name":name,"score":96-3*i,"credit":i%2+2,"gpa":4.0-Double(i)/5,"type":"必修","term":demo.term]) }
        data = demo
    }
}
