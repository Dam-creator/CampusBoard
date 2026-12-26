import Foundation

enum FeedTopic: String, CaseIterable {
    case all = "全部", notice = "通知", event = "活动", volunteer = "志愿", lecture = "讲座"

    var icon: String {
        switch self {
        case .all: "newspaper"
        case .notice: "bell"
        case .event: "calendar"
        case .volunteer: "heart"
        case .lecture: "person.wave.2"
        }
    }
}

enum FeedPeriod: String, CaseIterable, Identifiable {
    case any = "全部时间", week = "最近 7 天", month = "最近 30 天"
    var id: String { rawValue }

    var cutoff: Date? {
        switch self {
        case .any: nil
        case .week: Calendar.current.date(byAdding: .day, value: -7, to: .now)
        case .month: Calendar.current.date(byAdding: .day, value: -30, to: .now)
        }
    }
}

enum CreditTag: String, CaseIterable {
    case all = "全部", innovation = "创新学分", labor = "劳动学时"
}

func secureLink(_ raw: String?) -> URL? {
    guard let raw, var c = URLComponents(string: raw), let host = c.host, !host.isEmpty, c.user == nil, c.password == nil else { return nil }
    if c.scheme == "http", host == "mp.weixin.qq.com" || host.hasSuffix(".qpic.cn") { c.scheme = "https" }
    return c.scheme == "https" ? c.url : nil
}

struct MapEvent: Decodable, Hashable {
    let title, campus, place_id, room, start_at, end_at, day, original: String?
    let tags: [String]?
    let location_confidence: String?

    static let places = [
        "sha-staff-canteen":"教工餐厅","sha-hall":"礼堂","sha-report":"报告厅","sha-s1":"教学实验综合楼 S1",
        "sha-s":"教学实验综合楼 S","sha-n":"教学实验综合楼 N","sha-auto":"自动化楼","sha-field-main":"运动场",
        "sha-activity":"学生活动中心","sha-library":"图书馆","sha-clock":"钟楼","sha-office":"办公楼",
        "sha-east-wing":"东配楼","sha-sci":"理学楼","sha-info":"信息楼","sha-experimental":"实验楼",
        "sha-dorm-s":"雁南园","sha-dorm-n":"雁北园","xst-activity":"学生活动中心","xst-gym":"体育馆",
        "xst-pool":"游泳馆","xst-innovation":"创新创业基地","xst-teach-1":"教一楼","xst-teach-2":"教二楼",
        "xst-teach-3":"教三楼","xst-teach-4":"教四楼","xst-library":"图书馆","xst-future":"未来楼",
        "xst-auditorium":"礼堂","xst-dorm-10":"学十楼","xst-pines":"小松林","xst-sci":"科研楼","xst-main":"主楼"
    ]
    var location: String {
        let area = ["sha":"沙河校区","xst":"西土城校区"][campus ?? ""] ?? campus ?? ""
        let place = Self.places[place_id ?? ""] ?? place_id ?? ""
        return [area,place,room ?? ""].filter { !$0.isEmpty }.joined(separator:" · ")
    }
    var start: Date? { CampusTime.parse(start_at) ?? CampusTime.parse(day) }
    var time: String {
        guard let start else { return start_at ?? day ?? "" }
        let stamp = CampusTime.format(start, (start_at ?? "").isEmpty ? "M月d日" : "M月d日 HH:mm")
        guard let end = CampusTime.parse(end_at) else { return stamp }
        return stamp + " – " + CampusTime.format(end,CampusTime.calendar.isDate(start,inSameDayAs:end) ? "HH:mm" : "M月d日 HH:mm")
    }
}

struct FeedPayload: Decodable {
    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) {
            value = try? T(from: decoder)
        }
    }

    private static func decodeLossy<T: Decodable>(from container: inout UnkeyedDecodingContainer) -> [T] {
        var out: [T] = []
        while !container.isAtEnd {
            if (try? container.decodeNil()) == true { continue }
            let idx = container.currentIndex
            if let v = (try? container.decode(Lossy<T>.self))?.value {
                out.append(v)
            } else if container.currentIndex == idx {
                break
            }
        }
        return out
    }

    private static func decodeLossyArray<T: Decodable>(
        from c: KeyedDecodingContainer<Keys>,
        forKey key: Keys
    ) -> [T] {
        guard var u = try? c.nestedUnkeyedContainer(forKey: key) else { return [] }
        return decodeLossy(from: &u)
    }

    private static func decodeID<K: CodingKey>(from c: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let s = try? c.decode(String.self, forKey: key) { return s }
        if (try? c.decode(Bool.self, forKey: key)) != nil { return nil }
        if let i = try? c.decode(Int64.self, forKey: key) { return String(i) }
        if let u = try? c.decode(UInt64.self, forKey: key) { return String(u) }
        if let d = try? c.decode(Double.self, forKey: key), d.isFinite {
            return Int64(exactly: d).map(String.init) ?? String(d)
        }
        return nil
    }

    private static func decodeFiniteDouble<K: CodingKey>(from c: KeyedDecodingContainer<K>, forKey key: K) -> Double? {
        if (try? c.decode(Bool.self, forKey: key)) != nil { return nil }
        if let d = try? c.decode(Double.self, forKey: key) {
            return d.isFinite ? d : nil
        }
        if let s = try? c.decode(String.self, forKey: key) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let d = Double(trimmed), d.isFinite { return d }
        }
        return nil
    }

    private static func decodeInt<K: CodingKey>(from c: KeyedDecodingContainer<K>, forKey key: K) -> Int? {
        if (try? c.decode(Bool.self, forKey: key)) != nil { return nil }
        return try? c.decode(Int.self, forKey: key)
    }

    private static func decodeOptionalStringArray<K: CodingKey>(
        from c: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> [String]? {
        guard var u = try? c.nestedUnkeyedContainer(forKey: key) else { return nil }
        let values: [String] = decodeLossy(from: &u)
        return values
    }

    struct Article: Decodable {
        let id, talker, account: String?
        let title: String
        let url, digest: String?
        let ts: Double?
        let time, body: String?
        let imgs, tags: [String]?

        private enum CodingKeys: String, CodingKey {
            case id, talker, account, title, url, digest, ts, time, body, imgs, tags
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let rawTitle = try c.decode(String.self, forKey: .title)
            guard rawTitle.contains(where: { !$0.isWhitespace }) else {
                throw DecodingError.dataCorruptedError(forKey: .title, in: c, debugDescription: "Empty title")
            }
            id = FeedPayload.decodeID(from: c, forKey: .id)
            talker = try? c.decode(String.self, forKey: .talker)
            account = try? c.decode(String.self, forKey: .account)
            title = rawTitle
            url = try? c.decode(String.self, forKey: .url)
            digest = try? c.decode(String.self, forKey: .digest)
            ts = FeedPayload.decodeFiniteDouble(from: c, forKey: .ts).flatMap { (0...32_503_680_000_000).contains($0) ? $0 : nil }
            time = try? c.decode(String.self, forKey: .time)
            body = try? c.decode(String.self, forKey: .body)
            imgs = FeedPayload.decodeOptionalStringArray(from: c, forKey: .imgs)
            tags = FeedPayload.decodeOptionalStringArray(from: c, forKey: .tags)
        }
    }

    struct Source: Decodable {
        let name: String
        let talker: String?
        let count: Int?

        private enum CodingKeys: String, CodingKey { case name, talker, count }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let rawName = try c.decode(String.self, forKey: .name)
            guard rawName.contains(where: { !$0.isWhitespace }) else {
                throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "Empty source name")
            }
            name = rawName
            talker = try? c.decode(String.self, forKey: .talker)
            count = FeedPayload.decodeInt(from: c, forKey: .count)
        }
    }

    let generated: String?
    let count: Int?
    let sources: [Source]
    let items: [Article]
    let mapEvents: [MapEvent]

    private enum Keys: String, CodingKey { case generated, count, sources, items, mapEvents }

    init(from decoder: Decoder) throws {
        if let c = try? decoder.container(keyedBy: Keys.self) {
            generated = try? c.decode(String.self, forKey: .generated)
            count = Self.decodeInt(from: c, forKey: .count)
            sources = Self.decodeLossyArray(from: c, forKey: .sources)
            mapEvents = Self.decodeLossyArray(from: c, forKey: .mapEvents)
            var itemContainer = try c.nestedUnkeyedContainer(forKey: .items)
            let decoded: [Article] = Self.decodeLossy(from: &itemContainer)
            guard !decoded.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .items, in: c, debugDescription: "No valid articles")
            }
            items = decoded
        } else {
            var itemContainer = try decoder.unkeyedContainer()
            let decoded: [Article] = Self.decodeLossy(from: &itemContainer)
            guard !decoded.isEmpty else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "No valid articles")
                )
            }
            generated = nil
            count = nil
            sources = []
            items = decoded
            mapEvents = []
        }
    }

    private func key(_ url: String?) -> String? {
        guard let url, let c = URLComponents(string:url.replacingOccurrences(of:"&amp;",with:"&")), let host = c.host else { return nil }
        var pairs = c.queryItems ?? []
        if host == "mp.weixin.qq.com", pairs.contains(where: { $0.name == "mid" }) {
            pairs = pairs.filter { ["__biz","mid","idx"].contains($0.name) }
        }
        return host.lowercased() + c.path + "?" + pairs.map { $0.name + "=" + ($0.value ?? "") }.sorted().joined(separator:"&")
    }

    func entries() -> [FeedEntry] {
        func normalized(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }
        var links = [String:[MapEvent]](), titles = [String:[MapEvent]]()
        for event in mapEvents {
            if let link = key(event.original) { links[link,default:[]].append(event) }
            if let title = event.title, !title.isEmpty { titles[normalized(title),default:[]].append(event) }
        }
        var ids = Set<String>(), accounts = ChannelCatalog.byName
        var result = [FeedEntry]()
        for article in items {
            let title = (article.title).trimmingCharacters(in:.whitespacesAndNewlines)
            let account = [article.account,article.talker].compactMap { $0?.trimmingCharacters(in:.whitespacesAndNewlines) }.first { !$0.isEmpty } ?? "校园公众号"
            let fallback = article.url ?? "\(account)|\(title)|\(article.time ?? "")"
            let id = article.id.flatMap { $0.isEmpty ? nil : $0 } ?? fallback
            guard !title.isEmpty, ids.insert(id).inserted else { continue }
            let events = key(article.url).flatMap { links[$0] } ?? titles[normalized(title)] ?? []
            let channel = accounts[account] ?? ChannelCatalog.channel(account)
            accounts[account] = channel
            result.append(FeedEntry(id:id, title:title, channel:channel, article:article, events:events))
        }
        return result.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
}

struct FeedEntry: Identifiable {
    let id, title, summary, body, searchBlob: String
    let channel: Channel
    let date: Date?
    let url: URL?
    let images: [URL]
    let coverCandidates: [URL]
    let events: [MapEvent]
    let topics: Set<FeedTopic>
    let credits: [CreditTag]
    var source: String { channel.accountName }
    var topic: FeedTopic? { [.volunteer,.lecture,.event,.notice].first { topics.contains($0) } }
    var stamp: String { date.map { CampusTime.format($0,"MM.dd") } ?? "—" }

    init(id:String,title:String,channel:Channel,article:FeedPayload.Article,events:[MapEvent]) {
        self.id = id; self.title = title; self.channel = channel
        url = secureLink(article.url)
        let allImages = Array((article.imgs ?? []).lazy.compactMap(secureLink).prefix(10))
        images = Array(allImages.prefix(8))
        coverCandidates = Self.pickCoverCandidates(from: allImages)
        if let ts = article.ts, ts > 0 { date = Date(timeIntervalSince1970:ts > 1e11 ? ts / 1000 : ts) }
        else { date = CampusTime.parse(article.time) }
        self.events = events.sorted { ($0.start_at ?? "") < ($1.start_at ?? "") }
        let lines = (article.body ?? "").split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !["","[图]","[图片]"].contains($0) }
        body = lines.joined(separator:"\n\n")
        let digest = (article.digest ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        summary = digest.isEmpty || digest == title ? String(lines.joined(separator:" ").prefix(100)) : digest
        let tags = (article.tags ?? []) + events.flatMap { $0.tags ?? [] }
        let text = ([title,digest] + tags).joined(separator:" ")
        let search = [text,channel.shortName,channel.accountName,channel.aliases,body].joined(separator:" ").lowercased()
        searchBlob = search
        credits = [.innovation,.labor].filter { search.contains($0.rawValue) }
        let rules: [(FeedTopic,[String])] = [
            (.volunteer,["志愿","公益招募"]),(.lecture,["讲座","讲堂","学术报告","公开课","宣讲会","论坛预告","沙龙"]),
            (.event,["活动","大赛","比赛","竞赛","招募","演出","展览","抢票","工作坊","培训"]),
            (.notice,["通知","公告","公示","提醒","预警","章程","安排","指南","名单","征集"])]
        var matches = Set(rules.compactMap { topic, words in words.contains(where:text.contains) ? topic : nil })
        if channel.accountName == "志愿北邮" { matches.insert(.volunteer) }
        if !events.isEmpty { matches.insert(.event) }
        topics = matches
    }

    /// Prioritizes real representative article photos (JPG first, then non-GIF PNG, avoiding footer QR codes and decorative GIF strips).
    private static func pickCoverCandidates(from urls: [URL]) -> [URL] {
        guard !urls.isEmpty else { return [] }
        let pool = urls.count >= 4 ? Array(urls.dropLast()) : urls
        func rank(_ url: URL) -> Int {
            let s = url.absoluteString.lowercased()
            if s.contains("_gif/") || s.contains("wx_fmt=gif") || s.hasSuffix(".gif") { return 3 }
            if s.contains("_jpg/") || s.contains("wx_fmt=jpeg") || s.contains("wx_fmt=jpg") || s.hasSuffix(".jpg") || s.hasSuffix(".jpeg") { return 0 }
            if s.contains("_png/") || s.contains("wx_fmt=png") || s.hasSuffix(".png") { return 1 }
            return 2
        }
        let ranked = pool.enumerated()
            .filter { rank($0.element) < 3 }
            .sorted { a, b in
                let ra = rank(a.element), rb = rank(b.element)
                return ra != rb ? ra < rb : a.offset < b.offset
            }
            .map(\.element)
        return Array(ranked.prefix(4))
    }
}

struct FeedFilters: Equatable {
    var period = FeedPeriod.any
    var source: String?
    var group: ChannelGroup?
    var credit = CreditTag.all
    var newestFirst = true
    var following = false
    var topic = FeedTopic.all
    var query = ""

    func apply(_ entries: [FeedEntry], followed: Set<String>) -> [FeedEntry] {
        let terms = query.lowercased().split(whereSeparator:\.isWhitespace).map(String.init)
        let cutoff = period.cutoff
        let filtered = entries.filter { entry in
            (topic == .all || entry.topics.contains(topic))
                && (credit == .all || entry.credits.contains(credit))
                && (!following || followed.contains(entry.source))
                && (group == nil || group == entry.channel.group)
                && (source == nil || source == entry.source)
                && (cutoff.map { (entry.date ?? .distantPast) >= $0 } ?? true)
                && terms.allSatisfy { entry.searchBlob.contains($0) }
        }
        return newestFirst ? filtered : Array(filtered.reversed())
    }
}
