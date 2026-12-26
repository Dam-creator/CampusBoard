import Foundation

/// A page is an independent failure domain. Keep URLs stable so saved tasks retain their IDs.
struct OfficialPage: Hashable, Identifiable {
    let id: String
    let title: String
    let account: String
    let url: URL

    private init(_ id: String, _ title: String, _ account: String, _ path: String) {
        self.id = id
        self.title = title
        self.account = account
        self.url = URL(string: "https://" + path)!
    }

    static let all: [OfficialPage] = [
        .init("school", "校办 · 新闻动态", "北京邮电大学", "xwb.bupt.edu.cn/xwdt1.htm"),
        .init("students", "学生处 · 通知公告", "北京邮电大学学生处", "xsc.bupt.edu.cn/xgdt/tzgg.htm"),
        .init("events", "学生处 · 品牌活动", "北京邮电大学学生处", "xsc.bupt.edu.cn/xgdt/pphd.htm"),
        .init("service", "后勤部 · 通知公告", "北邮后勤部", "hq.bupt.edu.cn/tzgg.htm"),
        .init("life", "后勤部 · 动态新闻", "北邮后勤部", "hq.bupt.edu.cn/dtxw.htm"),
        .init("study", "教务部 · 通知公告", "北邮微教务", "jwbs.bupt.edu.cn/index/tzgg.htm"),
        .init("future", "未来学院 · 新闻动态", "北京邮电大学未来学院", "future.bupt.edu.cn/index/xwdt.htm"),
        .init("futureNotice", "未来学院 · 通知公告", "北京邮电大学未来学院", "future.bupt.edu.cn/index/tzgg.htm"),
        .init("math", "数学学院 · 学院动态", "北邮数学科学学院", "math.bupt.edu.cn/"),
        .init("seminar", "数学学院 · 学术交流", "北邮数学科学学院", "math.bupt.edu.cn/hzfz/xsjl.htm")
    ]

    struct Story: Codable {
        let id, account, title, url, time, digest: String
        let imgs: [String]
        let tags: [String]
    }

    private func capture(_ pattern: String, _ text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"<[^>]*>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\u{200B}", with: "").replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func date(_ row: String) -> String? {
        // Read only the publication field. A title or an excerpt may mention other dates.
        if let date = capture(#"<(?:span|time|p)\b[^>]*>\s*(?:<i></i>)?\s*((?:19|20)\d\d[-.]\d\d[-.]\d\d)\s*</"#, row) {
            return date.replacingOccurrences(of: ".", with: "-")
        }
        if let day = capture(#"<div class="wtime">\s*(\d{1,2})\s*<span>"#, row),
           let month = capture(#"<div class="wtime">\s*\d{1,2}\s*<span>(20\d\d-\d\d)</span>"#, row) {
            return month + "-" + (day.count == 1 ? "0" : "") + day
        }
        if let day = capture(#"<span>\s*(\d{1,2})\s*</span>\s*<(?:span|em)"#, row),
           let month = capture(#"<(?:span|em)\b[^>]*>\s*(20\d\d[-.]\d\d)\s*</"#, row) {
            return month.replacingOccurrences(of: ".", with: "-") + "-" + (day.count == 1 ? "0" : "") + day
        }
        return nil
    }

    func parse(_ bytes: Data) throws -> [Story] {
        guard let html = String(data: bytes, encoding: .utf8) else { throw PublicFailure.unreadable }
        var result = [Story]()
        var seen = Set<String>()
        for segment in html.components(separatedBy: "</li>").prefix(500) {
            guard let start = segment.range(of: #"<li\b"#, options: [.backwards, .caseInsensitive, .regularExpression]),
                  segment[start.lowerBound...].utf8.count < 12_000 else { continue }
            let row = String(segment[start.lowerBound...])
            guard let anchor = capture(#"(<a\b[^>]*\shref\s*=\s*["'](?:\.\./|/|\./)*info/\d+/\d+\.htm["'][^>]*>.*?</a>)"#, row),
                  let path = capture(#"href\s*=\s*["']((?:\.\./|/|\./)*info/\d+/\d+\.htm)["']"#, anchor),
                  let link = URL(string: path, relativeTo: url)?.absoluteURL, link.host == url.host,
                  let day = date(row), let parsed = CampusTime.parse(day), CampusTime.format(parsed, "yyyy-MM-dd") == day,
                  let rawTitle = capture(#"<a\b[^>]*\btitle=["']([^"']+)["']"#, anchor)
                    ?? capture(#"<h[1-4]\b[^>]*>(.*?)</h[1-4]>"#, anchor)
                    ?? capture(#"<a\b[^>]*>(.*?)</a>"#, anchor) else { continue }
            let headline = plain(rawTitle)
            guard (3...260).contains(headline.count), seen.insert(link.absoluteString).inserted else { continue }
            let intro = plain(capture(#"<p\b[^>]*>(.*?)</p>"#, anchor) ?? "")
            let img = capture(#"<img\b[^>]*\bsrc=["'](/__local/[a-z0-9/_.-]+\.(?:png|jpeg|jpg))["']"#, anchor)
                .flatMap { URL(string: $0, relativeTo: url)?.absoluteString }
            result.append(Story(id: link.absoluteString, account: account, title: headline,
                                url: link.absoluteString, time: day, digest: intro == day ? "" : String(intro.prefix(240)),
                                imgs: img.map { [$0] } ?? [], tags: [title]))
        }
        guard !result.isEmpty else { throw PublicFailure.unreadable }
        return result
    }
}
