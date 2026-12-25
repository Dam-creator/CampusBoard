import Foundation

typealias JWGLRow = [String:Any]
extension Dictionary where Key == String, Value == Any {
    func field(_ keys:String...) -> String {
        for k in keys {
            guard let value = self[k], !(value is NSNull) else { continue }
            if let items = value as? [Any] { return items.map { String(describing:$0) }.joined(separator:",") }
            guard value is NSNumber || value is String else { continue }
            let text = String(describing:value).trimmingCharacters(in:.whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        return ""
    }
}

struct TeachingWeeks: Codable {
    var numbers = Array(1...20)
    var current = 1
}

struct Course: Codable, Identifiable {
    var id = UUID()
    let name, start, end, location, teacher, weeks, type, credit, number, sections: String
    let day, first, last: Int

    init(_ row:JWGLRow) {
        name = row.field("courseName","kcmc","name")
        let weekday = row.field("weekDay","xqid","day")
        day = Int(weekday) ?? ["一":1,"二":2,"三":3,"四":4,"五":5,"六":6,"日":7,"天":7][String(weekday.suffix(1))] ?? 0
        start = row.field("startTime","start")
        end = row.field("endTIme","endTime","end")
        sections = row.field("sections","jcs")
        let parts = sections.split { !$0.isNumber }.compactMap { Int($0) }
        first = Int(row.field("startSection")) ?? parts.first ?? 0
        last = max(first,Int(row.field("endSection")) ?? parts.last ?? first)
        location = row.field("location","classroomName","cdmc","jxdd")
        teacher = row.field("teacherName","teacher","skjs","jsmc")
        weeks = row.field("weekName","weeks","zcd","week")
        type = row.field("courseType","kclb","type")
        credit = row.field("credit","xf")
        number = row.field("courseNo","kch","kcid")
    }
    var period: String { first > 0 ? "第\(first)–\(last)节" : sections }
    var time: String { [start,end].filter { !$0.isEmpty }.joined(separator:"–") }
    var weekday: String { (1...7).contains(day) ? "周" + String(Array("一二三四五六日")[day-1]) : "待定" }
}

struct Exam: Codable, Identifiable {
    var id = UUID()
    let name, time, place, seat, type: String
    let start, end: Date?
    init(_ row:JWGLRow) {
        let primaryName = row.field("courseName","kcmc","name","course","kcm","kcName","examName","ksname","subject","title")
        if !primaryName.isEmpty {
            name = primaryName
        } else {
            // Last-resort fallback so a valid exam row with an exotic key is never silently dropped
            name = row.compactMap { k, v -> String? in
                guard let s = v as? String else { return nil }
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty, t.rangeOfCharacter(from: .letters) != nil || t.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF }) else { return nil }
                let low = k.lowercased()
                if low.contains("place") || low.contains("room") || low.contains("addr") || low.contains("time") || low.contains("date") || low.contains("type") || low.contains("campus") { return nil }
                return t
            }.first ?? ""
        }

        let rawTime = row.field("examTime","kssj","time","ksqssj","kssjStr","kssjmc","startTime","zssj1")
        let dateOnly = row.field("examDate","ksrq","date","ksDate")
        let endRaw = row.field("endTime","endTIme","ksjssj","zssj2","end")
        if !rawTime.isEmpty {
            if !dateOnly.isEmpty && !rawTime.contains(dateOnly) && !rawTime.contains("-") && !rawTime.contains("年") {
                time = endRaw.isEmpty ? "\(dateOnly) \(rawTime)" : "\(dateOnly) \(rawTime)–\(endRaw)"
            } else if !endRaw.isEmpty && !rawTime.contains(endRaw) && !rawTime.contains("-") && !rawTime.contains("–") && !rawTime.contains("~") && !rawTime.contains("至") {
                time = "\(rawTime)–\(endRaw)"
            } else {
                time = rawTime
            }
        } else {
            time = dateOnly
        }

        let mainPlace = row.field("examinationPlace","place","cdmc","location","classroom","examAddress","examRoom","address","room","jsmc","kcdd")
        let campus = row.field("campusName","xqmc","campus")
        if !campus.isEmpty && !mainPlace.isEmpty && !mainPlace.contains(campus) {
            place = "\(campus) · \(mainPlace)"
        } else {
            place = mainPlace.isEmpty ? campus : mainPlace
        }

        seat = row.field("seatNo","zwh","seat","seatNumber","zuowei","kszw","seatNum")
        type = row.field("examType","ksxz","kslb","ksfs","examMode","type")

        if let range = CampusTime.parseExamRange(time, fallbackEnd: endRaw) {
            start = range.start
            end = range.end
        } else {
            start = nil
            end = nil
        }
    }
    var details: String { [time,place,seat.isEmpty ? "" : "座位 \(seat)",type].filter { !$0.isEmpty }.joined(separator:" · ") }
}

struct Grade: Codable, Identifiable {
    var id = UUID()
    let name, score, credit, gpa, type, term: String
    init(_ row:JWGLRow) {
        name = row.field("courseName","kcmc","name","course")
        score = row.field("score","cj","zf","grade","point")
        credit = row.field("credit","xf","creditValue")
        gpa = row.field("gpa","jd","gradePoint")
        type = row.field("examType","ksxz","type","courseType","kclb")
        term = row.field("term","xqmc","xnxq")
    }
}

struct CurriculumPage {
    let courses: [Course]
    let dates: [Int: String] // weekday (1=Mon...7=Sun) -> "yyyy-MM-dd"
}

struct AcademicsData: Codable {
    var term = ""
    var weeks = TeachingWeeks()
    var curriculum = [Int:[Course]]()
    var weekDates = [Int:[Int:String]]()
    var termStartMonday: String?
    var exams = [Exam]()
    var grades = [Grade]()

    enum CodingKeys: String, CodingKey {
        case term, weeks, curriculum, weekDates, termStartMonday, exams, grades
    }

    init(term: String = "", weeks: TeachingWeeks = TeachingWeeks(), curriculum: [Int:[Course]] = [:],
         weekDates: [Int:[Int:String]] = [:], termStartMonday: String? = nil, exams: [Exam] = [], grades: [Grade] = []) {
        self.term = term; self.weeks = weeks; self.curriculum = curriculum
        self.weekDates = weekDates; self.termStartMonday = termStartMonday
        self.exams = exams; self.grades = grades
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        term = try c.decodeIfPresent(String.self, forKey: .term) ?? ""
        weeks = try c.decodeIfPresent(TeachingWeeks.self, forKey: .weeks) ?? TeachingWeeks()
        curriculum = try c.decodeIfPresent([Int:[Course]].self, forKey: .curriculum) ?? [:]
        weekDates = try c.decodeIfPresent([Int:[Int:String]].self, forKey: .weekDates) ?? [:]
        termStartMonday = try c.decodeIfPresent(String.self, forKey: .termStartMonday)
        exams = try c.decodeIfPresent([Exam].self, forKey: .exams) ?? []
        grades = try c.decodeIfPresent([Grade].self, forKey: .grades) ?? []
    }

    /// Official BUPT academic calendar semester-1-Monday anchors (fallback when server dates are absent).
    static func buptAnchorMonday(for date: Date = .now) -> Date {
        let anchors: [(start: String, end: String)] = [
            ("2025-09-01", "2026-01-25"),
            ("2026-03-02", "2026-07-19"),
            ("2026-08-31", "2027-01-17"),
            ("2027-03-01", "2027-07-18"),
            ("2027-08-30", "2028-01-16")
        ]
        let day = CampusTime.calendar.startOfDay(for: date)
        for item in anchors {
            if let s = CampusTime.parse(item.start), let e = CampusTime.parse(item.end), day >= s && day <= e {
                return mondayOfWeek(containing: s)
            }
        }
        // Fallback: Autumn starts first Monday near Sep 1; Spring starts first Monday near Mar 1
        let comps = CampusTime.calendar.dateComponents([.year, .month], from: day)
        let year = comps.year ?? 2026
        let month = comps.month ?? 9
        let approx: Date
        if month >= 8 {
            approx = CampusTime.calendar.date(from: DateComponents(year: year, month: 9, day: 1)) ?? day
        } else if month == 1 {
            approx = CampusTime.calendar.date(from: DateComponents(year: year - 1, month: 9, day: 1)) ?? day
        } else {
            approx = CampusTime.calendar.date(from: DateComponents(year: year, month: 3, day: 1)) ?? day
        }
        return mondayOfWeek(containing: approx)
    }

    static func mondayOfWeek(containing date: Date) -> Date {
        let cal = CampusTime.calendar
        let start = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: start) // 1=Sun, 2=Mon...7=Sat
        let offset = weekday == 1 ? -6 : (2 - weekday)
        return cal.date(byAdding: .day, value: offset, to: start) ?? start
    }

    func resolvedTermStart(override: Date? = nil, reference: Date = .now) -> Date {
        if let override { return Self.mondayOfWeek(containing: override) }
        if let stored = termStartMonday, let parsed = CampusTime.parse(stored) {
            return Self.mondayOfWeek(containing: parsed)
        }
        return Self.buptAnchorMonday(for: reference)
    }

    func date(forWeek week: Int, weekday: Int, override: Date? = nil, now: Date = .now) -> Date {
        if override == nil, let raw = weekDates[week]?[weekday], let parsed = CampusTime.parse(raw) {
            return CampusTime.calendar.startOfDay(for: parsed)
        }
        let base = resolvedTermStart(override: override, reference: now)
        let delta = (week - 1) * 7 + (weekday - 1)
        return CampusTime.calendar.date(byAdding: .day, value: delta, to: base) ?? base
    }

    func weekRangeText(forWeek week: Int, override: Date? = nil, now: Date = .now) -> String {
        let mon = date(forWeek: week, weekday: 1, override: override, now: now)
        let sun = date(forWeek: week, weekday: 7, override: override, now: now)
        return "\(CampusTime.format(mon, "M.d"))–\(CampusTime.format(sun, "M.d"))"
    }

    func weekMonthLabel(forWeek week: Int, override: Date? = nil, now: Date = .now) -> String {
        let mon = date(forWeek: week, weekday: 1, override: override, now: now)
        return CampusTime.format(mon, "M月")
    }

    func currentWeekNumber(override: Date? = nil, now: Date = .now) -> Int {
        let cal = CampusTime.calendar
        let today = cal.startOfDay(for: now)
        // 1. Authoritative: if any server-fetched week's date map contains today (and no manual override)
        if override == nil {
            for (w, map) in weekDates {
                let parsed = map.values.compactMap { CampusTime.parse($0).map { cal.startOfDay(for: $0) } }
                if let lo = parsed.min(), let hi = parsed.max(), today >= lo && today <= hi {
                    return w
                }
            }
        }
        // 2. Compute from resolved semester-start Monday
        let base = resolvedTermStart(override: override, reference: now)
        let days = cal.dateComponents([.day], from: base, to: today).day ?? 0
        let computed = (days >= 0 ? days / 7 : (days - 6) / 7) + 1
        let minW = weeks.numbers.first ?? 1
        let maxW = weeks.numbers.last ?? 20
        return min(max(computed, minW), maxW)
    }

    mutating func absorbWeekDates(_ map: [Int: String], forWeek week: Int, now: Date = .now) {
        guard !map.isEmpty else { return }
        weekDates[week] = map
        // Derive termStartMonday from a weekday entry and cross-check against BUPT anchor
        // (protects against BUPT server occasionally returning today's dates when week=1 is requested)
        guard let (dayIdx, raw) = map.first(where: { $0.key == 1 }) ?? map.first,
              let parsed = CampusTime.parse(raw) else { return }
        let cal = CampusTime.calendar
        let mon = cal.date(byAdding: .day, value: -(dayIdx - 1), to: cal.startOfDay(for: parsed)) ?? parsed
        let inferredStart = cal.date(byAdding: .day, value: -(week - 1) * 7, to: mon) ?? mon
        let anchor = Self.buptAnchorMonday(for: now)
        let diffDays = abs(cal.dateComponents([.day], from: anchor, to: inferredStart).day ?? 999)
        if diffDays <= 14 {
            termStartMonday = CampusTime.format(Self.mondayOfWeek(containing: inferredStart), "yyyy-MM-dd")
        } else if termStartMonday == nil {
            termStartMonday = CampusTime.format(anchor, "yyyy-MM-dd")
        }
    }
    var upcoming: [Exam] {
        exams.filter { exam in
            guard let start = exam.start else { return true }
            return CampusTime.days(to: start) >= 0
        }.sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
    }
    var credits: Double { grades.compactMap { Double($0.credit) }.reduce(0,+) }
    var gpa: String {
        var points = 0.0, total = 0.0
        for item in grades {
            guard let credit = Double(item.credit),credit > 0, let gpa = Double(item.gpa) else { continue }
            points += credit * gpa; total += credit
        }
        return total > 0 ? String(format:"%.2f",points / total) : "—"
    }
    var average: String {
        var weighted = 0.0, totalCredits = 0.0
        for item in grades {
            guard let sc = Double(item.score), let cr = Double(item.credit), cr > 0 else { continue }
            weighted += sc * cr; totalCredits += cr
        }
        if totalCredits > 0 { return String(format:"%.1f", weighted / totalCredits) }
        let scores = grades.compactMap { Double($0.score) }
        return scores.isEmpty ? "—" : String(format:"%.1f",scores.reduce(0,+)/Double(scores.count))
    }
}
