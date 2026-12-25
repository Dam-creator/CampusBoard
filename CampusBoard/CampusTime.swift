import Foundation

enum CampusTime {
    static let calendar: Calendar = {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(identifier:"Asia/Shanghai")!
        c.firstWeekday = 2
        return c
    }()
    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier:"zh_CN")
        f.calendar = calendar; f.timeZone = calendar.timeZone
        f.dateFormat = pattern
        return f.string(from:date)
    }
    static func parse(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        if text.contains("T"), let stamp = ISO8601DateFormatter().date(from:text) { return stamp }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let num = Double(trimmed), num > 1_000_000_000 {
            return Date(timeIntervalSince1970: num > 100_000_000_000 ? num / 1000.0 : num)
        }
        let normalized = trimmed.replacingOccurrences(of: "：", with: ":")
        let parts = normalized.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard parts.count >= 3, (1900...2200).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        var c = DateComponents(year:parts[0],month:parts[1],day:parts[2])
        if parts.count >= 5, (0...23).contains(parts[3]), (0...59).contains(parts[4]) {
            c.hour = parts[3]; c.minute = parts[4]
        }
        return calendar.date(from:c)
    }

    /// Parses all BUPT exam time formats:
    /// "2026-12-28 09:00-11:00", "2026-12-28(09:00-11:00)", "2026年12月28日 09:00至11:00", "2026/12/28 09:00~11:00", or date-only.
    static func parseExamRange(_ text: String?, fallbackEnd: String? = nil) -> (start: Date, end: Date)? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if let num = Double(raw), num > 1_000_000_000 {
            let s = Date(timeIntervalSince1970: num > 100_000_000_000 ? num / 1000.0 : num)
            return (s, s.addingTimeInterval(7200))
        }
        let s = raw.replacingOccurrences(of: "：", with: ":")
        guard let dateMatch = s.firstMatch(of: #/(\d{4})\s*[-\/.年]\s*(\d{1,2})\s*[-\/.月]\s*(\d{1,2})/#),
              let y = Int(dateMatch.1), let mo = Int(dateMatch.2), let d = Int(dateMatch.3),
              (1900...2200).contains(y), (1...12).contains(mo), (1...31).contains(d) else {
            if let fallback = parse(s) { return (fallback, fallback.addingTimeInterval(7200)) }
            return nil
        }
        let rest = String(s[dateMatch.range.upperBound...])
        let clocks = rest.matches(of: #/(\d{1,2})\s*:\s*(\d{2})/#).compactMap { m -> (Int, Int)? in
            guard let h = Int(m.1), let mi = Int(m.2), (0...23).contains(h), (0...59).contains(mi) else { return nil }
            return (h, mi)
        }
        var sc = DateComponents(year: y, month: mo, day: d, hour: clocks.first?.0 ?? 9, minute: clocks.first?.1 ?? 0)
        guard let start = calendar.date(from: sc) else { return nil }
        var end: Date?
        if clocks.count >= 2 {
            let ec = DateComponents(year: y, month: mo, day: d, hour: clocks[1].0, minute: clocks[1].1)
            if let e = calendar.date(from: ec), e > start { end = e }
        } else if let fb = fallbackEnd?.replacingOccurrences(of: "：", with: ":"), !fb.isEmpty {
            if let e = parse(fb), e > start {
                end = e
            } else if let m = fb.firstMatch(of: #/(\d{1,2})\s*:\s*(\d{2})/#), let h = Int(m.1), let mi = Int(m.2) {
                sc.hour = h; sc.minute = mi
                if let e = calendar.date(from: sc), e > start { end = e }
            }
        }
        return (start, end ?? start.addingTimeInterval(7200))
    }
    static func days(to date:Date, from now:Date = .now) -> Int {
        calendar.dateComponents([.day],from:calendar.startOfDay(for:now),to:calendar.startOfDay(for:date)).day ?? 0
    }
}
