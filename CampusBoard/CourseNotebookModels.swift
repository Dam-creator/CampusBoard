import Foundation

enum CourseSortMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case photoCount = "按照片数"
    case manual = "自定义排序"

    var id: String { rawValue }
}

enum CoursePhotoKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case classNotes = "课堂笔记"
    case homework = "作业"

    var id: String { rawValue }
    var albumSuffix: String { rawValue }
    var icon: String { self == .classNotes ? "camera.viewfinder" : "doc.text.image" }
    var emptyTitle: String { self == .classNotes ? "还没有课堂笔记" : "还没有作业照片" }
    var emptyHint: String {
        self == .classNotes
            ? "拍下板书或 PPT，也可以从相册导入，按上课日期整理。"
            : "拍下题目和解题过程，或从相册导入作业照片。"
    }
}

struct CourseEntryMeta: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var teacher: String
    var location: String
    var credit: String
    var isCustom: Bool
    var termID: String? = nil
}

struct CoursePhotoRecord: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var courseKey: String
    var kind: CoursePhotoKind
    var assetLocalIdentifier: String
    var sessionDateKey: String
    var capturedAt: Date
    var caption: String = ""
    var termID: String? = nil

    var sessionDate: Date { CampusTime.parse(sessionDateKey) ?? capturedAt }
}

struct CoursePhotoDateGroup: Identifiable, Sendable {
    let dateKey: String
    let date: Date
    let photos: [CoursePhotoRecord]
    var id: String { dateKey }

    var headerTitle: String {
        let title = CampusTime.format(date, "M月d日 · EEE")
        if CampusTime.calendar.isDateInToday(date) { return title + " · 今天" }
        if CampusTime.calendar.isDateInYesterday(date) { return title + " · 昨天" }
        return title
    }
}

struct CourseFreeNote: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var courseKey: String
    var title: String = ""
    var body: String = ""
    var sessionDateKey: String
    var isPinned: Bool = false
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var termID: String? = nil

    var sessionDate: Date { CampusTime.parse(sessionDateKey) ?? updatedAt }

    private func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var displayTitle: String {
        lines(title).first ?? lines(body).first ?? "新建随心记"
    }

    var previewText: String {
        let content = lines(body)
        let text = content.dropFirst(content.first == displayTitle ? 1 : 0).joined(separator: " ")
        return text.count > 100 ? String(text.prefix(100)) + "…" : text
    }
}
