import Foundation
import Combine

enum TaskSourceKind:String,Codable { case manual, feed, exam, course }
struct CampusTask: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var dueDate: Date?
    var isComplete = false
    var note: String?
    var sourceKind: TaskSourceKind?
    var sourceLabel: String?
    var sourceURL: String?
}

@MainActor final class TaskStore: ObservableObject {
    private let defaults:UserDefaults
    private let key = "campusTasks.v1"
    @Published private(set) var tasks:[CampusTask]
    init(defaults:UserDefaults = .standard) {
        self.defaults = defaults
        tasks = (try? JSONDecoder().decode([CampusTask].self,from:defaults.data(forKey:key) ?? Data())) ?? []
    }
    func save(_ task:CampusTask) {
        if let index = tasks.firstIndex(where:{ $0.id == task.id }) { tasks[index] = task }
        else { tasks.append(task) }
        persist()
    }
    func delete(_ task:CampusTask) { tasks.removeAll { $0.id == task.id }; persist() }
    private func persist() { if let data = try? JSONEncoder().encode(tasks) { defaults.set(data,forKey:key) } }
    private func add(_ task:CampusTask) -> Bool {
        guard !tasks.contains(where:{ $0.title == task.title && $0.sourceKind == task.sourceKind && $0.sourceLabel == task.sourceLabel }) else { return false }
        save(task); return true
    }
    @discardableResult func addFromFeed(entry:FeedEntry) -> Bool {
        let event = entry.events.first { ($0.start ?? .distantPast) >= Date() } ?? entry.events.first
        return add(CampusTask(title:entry.title,dueDate:event?.start,note:event?.location,sourceKind:.feed,sourceLabel:entry.source,sourceURL:entry.url?.absoluteString))
    }
    @discardableResult func addFromExam(exam:Exam) -> Bool {
        add(CampusTask(title:exam.name + " 考试",dueDate:exam.start,note:exam.details,sourceKind:.exam,sourceLabel:"考试安排"))
    }
    @discardableResult func addFromCourse(course:Course, date:Date? = nil) -> Bool {
        var due = date
        if let base = date, !course.start.isEmpty {
            let prefix = CampusTime.format(base, "yyyy-MM-dd ")
            if let exact = CampusTime.parse(prefix + course.start) { due = exact }
        }
        let dateText = date.map { CampusTime.format($0, "M月d日") }
        let note = [dateText, course.weekday, course.time, course.location, course.teacher]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return add(CampusTask(title:course.name, dueDate:due, note:note, sourceKind:.course, sourceLabel:"课程表"))
    }
}
