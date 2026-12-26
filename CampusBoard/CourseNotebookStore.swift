import Combine
import Photos
import UIKit

@MainActor
final class CourseNotebookStore: ObservableObject {
    @Published private(set) var customCourses: [CourseEntryMeta] = []
    @Published private(set) var sortMode: CourseSortMode = .photoCount
    @Published private(set) var customCourseOrder: [String] = []
    @Published private(set) var photos: [CoursePhotoRecord] = []
    @Published private(set) var notes: [CourseFreeNote] = []
    @Published private(set) var albumIdentifiers: [String: String] = [:]
    @Published var statusMessage: String?
    @Published private(set) var isSyncing = false

    let photoManager = CoursePhotoLibraryManager()
    private let isDemo = ProcessInfo.processInfo.arguments.contains("-demo-academics")
    private let file: URL
    private var loadFailed = false
    var canModifyData: Bool { !loadFailed }
    private var courseNames: [String: String] = [:]
    private var curriculumNames: [String: String] = [:]
    private var debounce: Task<Void, Never>?
    private var foreground: AnyCancellable?

    private struct Saved: Codable {
        let customCourses: [CourseEntryMeta]
        let photos: [CoursePhotoRecord]
        let notes: [CourseFreeNote]
        let albumIdentifiers: [String: String]
        let courseNames: [String: String]?
        let sortMode: CourseSortMode?
        let customCourseOrder: [String]?
    }

    init() {
        file = URL.applicationSupportDirectory.appendingPathComponent(
            isDemo ? "course-notebooks-demo-v1.json" : "course-notebooks-v1.json"
        )
        do {
            let saved = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: file))
            customCourses = saved.customCourses
            photos = saved.photos
            notes = saved.notes
            albumIdentifiers = saved.albumIdentifiers
            courseNames = saved.courseNames ?? [:]
            sortMode = saved.sortMode ?? .photoCount
            customCourseOrder = saved.customCourseOrder ?? []
        } catch CocoaError.fileReadNoSuchFile {
            // First launch.
        } catch {
            loadFailed = true
            statusMessage = "课程笔记读取失败，已保留原文件。请重新打开应用。"
        }

        photoManager.onLibraryChanged = { [weak self] in
            Task { @MainActor [weak self] in self?.scheduleSync() }
        }
        foreground = NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.scheduleSync() }
            }
        if photoManager.canRead {
            photoManager.startObserving()
            scheduleSync()
        }
    }

    deinit {
        debounce?.cancel()
        photoManager.stopObserving()
    }

    private func persist() {
        guard !loadFailed else {
            statusMessage = "无法读取原有课程笔记，本次更改尚未保存。"
            return
        }
        do {
            let saved = Saved(customCourses: customCourses, photos: photos, notes: notes,
                              albumIdentifiers: albumIdentifiers, courseNames: courseNames,
                              sortMode: sortMode, customCourseOrder: customCourseOrder)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: file, options: .atomic)
        } catch {
            statusMessage = "课程笔记保存失败，请检查设备存储空间。"
        }
    }

    nonisolated static func normalizeCourseKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    nonisolated static func dateKey(for date: Date) -> String {
        CampusTime.format(date, "yyyy-MM-dd")
    }

    func albumKey(courseKey: String, kind: CoursePhotoKind) -> String {
        "\(courseKey)|\(kind.rawValue)"
    }

    func setSortMode(_ mode: CourseSortMode) {
        guard mode != sortMode else { return }
        sortMode = mode
        persist()
    }

    func moveCourse(draggedId: String, to targetId: String, currentOrder: [String]) {
        guard draggedId != targetId,
              let fromIndex = currentOrder.firstIndex(of: draggedId),
              let toIndex = currentOrder.firstIndex(of: targetId) else { return }
        var order = currentOrder
        order.remove(at: fromIndex)
        order.insert(draggedId, at: toIndex)
        customCourseOrder = order
        if sortMode != .manual { sortMode = .manual }
        persist()
    }

    func allCourses(merging academics: AcademicsStore) -> [CourseEntryMeta] {
        var entries: [String: CourseEntryMeta] = [:]
        func merge(_ entry: CourseEntryMeta) {
            guard !entry.id.isEmpty else { return }
            var result = entries[entry.id] ?? entry
            if result.teacher.isEmpty { result.teacher = entry.teacher }
            if result.location.isEmpty { result.location = entry.location }
            if result.credit.isEmpty { result.credit = entry.credit }
            entries[entry.id] = result
        }
        let curriculum = academics.data.curriculum
        for week in curriculum.keys.sorted() {
            for course in curriculum[week] ?? [] {
                let name = course.name.trimmingCharacters(in: .whitespacesAndNewlines)
                merge(CourseEntryMeta(id: Self.normalizeCourseKey(name), name: name, teacher: course.teacher,
                                      location: course.location, credit: course.credit, isCustom: false))
            }
        }
        curriculumNames = entries.mapValues(\.name)
        for course in customCourses { merge(course) }

        var photoTotals: [String: Int] = [:]
        var noteTotals: [String: Int] = [:]
        var activity: [String: Date] = [:]
        for photo in photos {
            photoTotals[photo.courseKey, default: 0] += 1
            activity[photo.courseKey] = max(activity[photo.courseKey] ?? .distantPast, photo.capturedAt)
        }
        for note in notes {
            noteTotals[note.courseKey, default: 0] += 1
            activity[note.courseKey] = max(activity[note.courseKey] ?? .distantPast, note.updatedAt)
        }
        for key in activity.keys where entries[key] == nil {
            entries[key] = CourseEntryMeta(id: key, name: courseNames[key] ?? key, teacher: "",
                                           location: "", credit: "", isCustom: false)
        }
        func byPhotoCountDesc(_ lhs: CourseEntryMeta, _ rhs: CourseEntryMeta) -> Bool {
            let lhsPhotos = photoTotals[lhs.id, default: 0]
            let rhsPhotos = photoTotals[rhs.id, default: 0]
            if lhsPhotos != rhsPhotos { return lhsPhotos > rhsPhotos }
            let lhsNotes = noteTotals[lhs.id, default: 0]
            let rhsNotes = noteTotals[rhs.id, default: 0]
            if lhsNotes != rhsNotes { return lhsNotes > rhsNotes }
            let lhsDate = activity[lhs.id] ?? .distantPast
            let rhsDate = activity[rhs.id] ?? .distantPast
            if lhsDate != rhsDate { return lhsDate > rhsDate }
            let order = lhs.name.localizedStandardCompare(rhs.name)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }

        guard sortMode == .manual, !customCourseOrder.isEmpty else {
            return entries.values.sorted(by: byPhotoCountDesc)
        }
        // Keep saved positions, then sort only courses added since the last drag.
        let ordered = customCourseOrder.compactMap { entries.removeValue(forKey: $0) }
        return ordered + entries.values.sorted(by: byPhotoCountDesc)
    }

    @discardableResult
    func addCustomCourse(name: String, teacher: String = "", location: String = "") -> CourseEntryMeta {
        let key = Self.normalizeCourseKey(name)
        let course = CourseEntryMeta(id: key, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                     teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines),
                                     location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                                     credit: "", isCustom: true)
        if let existing = customCourses.first(where: { $0.id == key }) { return existing }
        guard !key.isEmpty else { statusMessage = "请输入课程名称。"; return course }
        customCourses.append(course)
        courseNames[key] = course.name
        persist()
        return course
    }

    func deleteCustomCourse(_ courseKey: String) {
        customCourses.removeAll { $0.id == courseKey }
        if latestActivityDate(courseKey: courseKey) == nil {
            customCourseOrder.removeAll { $0 == courseKey }
        }
        persist()
    }

    func groupedPhotos(courseKey: String, kind: CoursePhotoKind) -> [CoursePhotoDateGroup] {
        let matching = photos.filter { $0.courseKey == courseKey && $0.kind == kind }
        let groups = Dictionary(grouping: matching, by: \.sessionDateKey)
        return groups.map { key, records in
            let sorted = records.sorted {
                if $0.capturedAt != $1.capturedAt { return $0.capturedAt > $1.capturedAt }
                return $0.assetLocalIdentifier < $1.assetLocalIdentifier
            }
            return CoursePhotoDateGroup(dateKey: key, date: sorted[0].sessionDate, photos: sorted)
        }.sorted { $0.dateKey > $1.dateKey }
    }

    func totalPhotoCount(courseKey: String) -> Int {
        photos.lazy.filter { $0.courseKey == courseKey }.count
    }

    func photoCount(courseKey: String, kind: CoursePhotoKind) -> Int {
        photos.lazy.filter { $0.courseKey == courseKey && $0.kind == kind }.count
    }

    func noteCount(courseKey: String) -> Int {
        notes.lazy.filter { $0.courseKey == courseKey }.count
    }

    func latestActivityDate(courseKey: String) -> Date? {
        let photo = photos.lazy.filter { $0.courseKey == courseKey }.map(\.capturedAt).max()
        let note = notes.lazy.filter { $0.courseKey == courseKey }.map(\.updatedAt).max()
        return [photo, note].compactMap { $0 }.max()
    }

    func notes(for courseKey: String) -> [CourseFreeNote] {
        notes.filter { $0.courseKey == courseKey }.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.updatedAt > $1.updatedAt
        }
    }

    // MainActor is reentrant across PhotoKit awaits. Queue entire album transactions
    // so a stale snapshot can never undo a just-completed import or deletion.
    private var albumBusy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private func beginAlbumOperation() async {
        if albumBusy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            albumBusy = true
        }
    }

    private func endAlbumOperation() {
        if waiters.isEmpty { albumBusy = false }
        else { waiters.removeFirst().resume() }
    }

    private func authorizeWrite() async -> Bool {
        guard !loadFailed, !Task.isCancelled else { return false }
        statusMessage = nil
        guard await photoManager.requestReadWriteAuthorization() else {
            statusMessage = "请在设置中允许访问照片，以便归档课程照片。"
            return false
        }
        return !Task.isCancelled
    }

    @discardableResult
    func saveCapturedPhoto(_ image: UIImage, courseName: String, kind: CoursePhotoKind, sessionDate: Date) async -> Bool {
        await importPickedAssets([], fallbackImages: [image], courseName: courseName, kind: kind, sessionDate: sessionDate) == 1
    }

    @discardableResult
    func importPickedAssets(_ assetIds: [String], fallbackImages: [UIImage], courseName: String,
                            kind: CoursePhotoKind, sessionDate: Date) async -> Int {
        let name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ids = Set(assetIds.filter { !$0.isEmpty })
        guard !name.isEmpty, !ids.isEmpty || !fallbackImages.isEmpty else { return 0 }
        await beginAlbumOperation()
        defer { endAlbumOperation() }
        guard await authorizeWrite() else { return 0 }
        let key = Self.normalizeCourseKey(name)
        let album = albumKey(courseKey: key, kind: kind)
        let session = Self.dateKey(for: sessionDate)
        var count = 0

        func record(_ assets: [CoursePhotoLibraryManager.AlbumAsset], in albumId: String) {
            albumIdentifiers[album] = albumId
            courseNames[key] = name
            var updated = photos
            var indices: [String: Int] = [:]
            for (index, photo) in photos.enumerated() where photo.courseKey == key && photo.kind == kind {
                indices[photo.assetLocalIdentifier] = index
            }
            for (id, date) in assets {
                if indices[id] == nil {
                    updated.append(CoursePhotoRecord(courseKey: key, kind: kind, assetLocalIdentifier: id,
                                                     sessionDateKey: session, capturedAt: date))
                    count += 1
                }
            }
            photos = updated
            persist()
        }

        if !ids.isEmpty {
            do {
                let result = try await photoManager.attachExistingAssets(assetIds: Array(ids), courseName: name,
                                                                          kind: kind, savedAlbumId: albumIdentifiers[album])
                let dates = await photoManager.creationDates(for: result.attachedIds)
                record(result.attachedIds.map { ($0, dates[$0] ?? .now) }, in: result.albumId)
                if result.attachedIds.count < ids.count { statusMessage = "部分照片无法访问，请检查照片访问权限。" }
            } catch { statusMessage = "导入失败，\(error.localizedDescription)" }
        }
        // The picker supplies fallback images only for items without identifiers.
        for image in fallbackImages {
            if Task.isCancelled { break }
            do {
                let capturedAt = Date.now
                let result = try await photoManager.saveCapturedImage(image, courseName: name, kind: kind,
                                                                       savedAlbumId: albumIdentifiers[album])
                record([(result.assetId, capturedAt)], in: result.albumId)
            } catch {
                statusMessage = "照片保存失败，\(error.localizedDescription)"
                break
            }
        }
        return count
    }

    func updatePhotoSessionDate(_ record: CoursePhotoRecord, newDate: Date) {
        guard let index = photos.firstIndex(where: { $0.id == record.id }) else { return }
        photos[index].sessionDateKey = Self.dateKey(for: newDate)
        persist()
    }

    func updatePhotoCaption(_ record: CoursePhotoRecord, caption: String) {
        guard let index = photos.firstIndex(where: { $0.id == record.id }) else { return }
        photos[index].caption = caption
        persist()
    }

    func removePhotoFromCourse(_ record: CoursePhotoRecord, deleteFromSystem: Bool) async {
        await beginAlbumOperation()
        defer { endAlbumOperation() }
        guard let photo = photos.first(where: { $0.id == record.id }), await authorizeWrite() else { return }
        let id = photo.assetLocalIdentifier
        do {
            if deleteFromSystem {
                try await photoManager.deleteFromSystemLibrary(assetId: id)
                photos.removeAll { $0.assetLocalIdentifier == id }
            } else {
                let key = albumKey(courseKey: photo.courseKey, kind: photo.kind)
                var albumId = albumIdentifiers[key]
                if albumId == nil {
                    let displayName = resolvedCourseName(for: photo.courseKey)
                    if let snap = try? await photoManager.snapshot(courseName: displayName, kind: photo.kind, savedAlbumId: nil) {
                        albumId = snap.albumId
                        albumIdentifiers[key] = snap.albumId
                    }
                }
                let fullAccess = photoManager.authorizationStatus() == .authorized
                if let albumId {
                    do {
                        try await photoManager.removeFromAlbum(assetId: id, albumId: albumId)
                    } catch {
                        if !fullAccess || photoManager.assetExists(id) { throw error }
                    }
                } else if !fullAccess || photoManager.assetExists(id) {
                    statusMessage = "未找到对应的系统课程相册，请在系统相册中检查或先同步。"
                    return
                }
                photos.removeAll { $0.id == photo.id }
            }
            persist()
        } catch { statusMessage = "移除失败，\(error.localizedDescription)" }
    }

    func resolvedCourseName(for courseKey: String) -> String {
        if let name = curriculumNames[courseKey], !name.isEmpty { return name }
        if let name = courseNames[courseKey], !name.isEmpty { return name }
        if let custom = customCourses.first(where: { $0.id == courseKey }) { return custom.name }
        return courseKey
    }

    // MARK: - Two-Way PhotoKit Sync

    func scheduleSync() {
        guard !isDemo, photoManager.canRead else { return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            await self.syncAllKnownAlbums()
        }
    }

    func syncCourseAlbum(courseName: String, kind: CoursePhotoKind) async {
        guard !isDemo else { return }
        let name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, photoManager.canRead, !loadFailed else { return }
        await beginAlbumOperation()
        defer { endAlbumOperation() }
        isSyncing = true
        defer { isSyncing = false }
        await syncSingleAlbumUnlocked(courseName: name, kind: kind)
    }

    func syncAllKnownAlbums() async {
        guard !isDemo, photoManager.canRead, !loadFailed else { return }
        await beginAlbumOperation()
        defer { endAlbumOperation() }
        isSyncing = true
        defer { isSyncing = false }

        var targets: [(key: String, name: String, kind: CoursePhotoKind)] = []
        var seen: Set<String> = []

        func addTarget(key: String, name: String, kind: CoursePhotoKind) {
            let token = albumKey(courseKey: key, kind: kind)
            guard !key.isEmpty, !name.isEmpty, seen.insert(token).inserted else { return }
            targets.append((key, name, kind))
        }

        for token in albumIdentifiers.keys {
            let parts = token.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, let kind = CoursePhotoKind(rawValue: parts[1]) {
                addTarget(key: parts[0], name: resolvedCourseName(for: parts[0]), kind: kind)
            }
        }
        for photo in photos where !photo.assetLocalIdentifier.hasPrefix("demo:") {
            addTarget(key: photo.courseKey, name: resolvedCourseName(for: photo.courseKey), kind: photo.kind)
        }
        for (key, name) in curriculumNames {
            for kind in CoursePhotoKind.allCases {
                addTarget(key: key, name: name, kind: kind)
            }
        }
        for custom in customCourses {
            for kind in CoursePhotoKind.allCases {
                addTarget(key: custom.id, name: custom.name, kind: kind)
            }
        }

        for target in targets {
            if Task.isCancelled { break }
            await syncSingleAlbumUnlocked(courseName: target.name, kind: target.kind)
        }
    }

    private func syncSingleAlbumUnlocked(courseName: String, kind: CoursePhotoKind) async {
        let key = Self.normalizeCourseKey(courseName)
        let token = albumKey(courseKey: key, kind: kind)
        let savedId = albumIdentifiers[token]
        let authStatus = photoManager.authorizationStatus()

        do {
            guard let snap = try await photoManager.snapshot(courseName: courseName, kind: kind, savedAlbumId: savedId) else {
                // Album was deleted externally in Apple Photos (only prune when we previously linked it and have full readWrite access).
                if savedId != nil && authStatus == .authorized {
                    albumIdentifiers.removeValue(forKey: token)
                    let before = photos.count
                    photos.removeAll { $0.courseKey == key && $0.kind == kind && !$0.assetLocalIdentifier.hasPrefix("demo:") }
                    if photos.count != before || savedId != nil { persist() }
                }
                return
            }

            var changed = false
            if albumIdentifiers[token] != snap.albumId {
                albumIdentifiers[token] = snap.albumId
                changed = true
            }
            if courseNames[key] != courseName {
                courseNames[key] = courseName
                changed = true
            }

            let liveIds = Set(snap.assets.map(\.assetId))
            var updated = photos

            if authStatus == .authorized {
                let beforeCount = updated.count
                updated.removeAll {
                    $0.courseKey == key && $0.kind == kind &&
                    !$0.assetLocalIdentifier.hasPrefix("demo:") &&
                    !liveIds.contains($0.assetLocalIdentifier)
                }
                if updated.count != beforeCount { changed = true }
            }

            let existingIds = Set(updated.filter { $0.courseKey == key && $0.kind == kind }.map(\.assetLocalIdentifier))
            for asset in snap.assets where !existingIds.contains(asset.assetId) {
                updated.append(CoursePhotoRecord(
                    courseKey: key,
                    kind: kind,
                    assetLocalIdentifier: asset.assetId,
                    sessionDateKey: Self.dateKey(for: asset.creationDate),
                    capturedAt: asset.creationDate
                ))
                changed = true
            }

            if changed {
                photos = updated
                persist()
            }
        } catch {
            // Keep existing local metadata when PhotoKit is temporarily unavailable.
        }
    }

    // MARK: - Freeform Notes (随心记)

    @discardableResult
    func createNote(courseName: String, sessionDate: Date) -> CourseFreeNote {
        let name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.normalizeCourseKey(name)
        if !key.isEmpty { courseNames[key] = name }
        let note = CourseFreeNote(
            courseKey: key,
            title: "",
            body: "",
            sessionDateKey: Self.dateKey(for: sessionDate),
            isPinned: false,
            createdAt: .now,
            updatedAt: .now
        )
        notes.insert(note, at: 0)
        persist()
        return note
    }

    func saveNote(_ note: CourseFreeNote) {
        var edited = note
        edited.updatedAt = .now
        if let idx = notes.firstIndex(where: { $0.id == edited.id }) {
            notes[idx] = edited
        } else {
            notes.insert(edited, at: 0)
        }
        persist()
    }

    func togglePinNote(_ id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].isPinned.toggle()
        notes[idx].updatedAt = .now
        persist()
    }

    func deleteNote(_ id: UUID) {
        let before = notes.count
        notes.removeAll { $0.id == id }
        if notes.count != before { persist() }
    }

    func deleteEmptyNoteIfNeeded(_ id: UUID) {
        guard let note = notes.first(where: { $0.id == id }) else { return }
        let t = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = note.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty && b.isEmpty {
            deleteNote(id)
        }
    }

    // MARK: - Demo Seeding & Offline Demo Previews (-demo-academics only)

    func seedDemoContentIfNeeded(academics: AcademicsStore) {
        guard isDemo, !loadFailed else { return }
        let isEmpty = photos.isEmpty && notes.isEmpty
        let legacyIDs: Set<String> = ["demo:board-1", "demo:board-2", "demo:board-3",
                                      "demo:board-4", "demo:hw-1", "demo:hw-2"]
        guard isEmpty || (photos.count == legacyIDs.count && Set(photos.map(\.assetLocalIdentifier)) == legacyIDs)
        else { return }
        let all = allCourses(merging: academics)
        guard all.count >= 3 else { return }

        let cal = CampusTime.calendar
        let today = Date.now
        let twoDaysAgo = cal.date(byAdding: .day, value: -2, to: today) ?? today
        let fiveDaysAgo = cal.date(byAdding: .day, value: -5, to: today) ?? today

        func additionalPhotos(second: CourseEntryMeta, third: CourseEntryMeta) -> [CoursePhotoRecord] {
            [
                CoursePhotoRecord(courseKey: second.id, kind: .classNotes, assetLocalIdentifier: "demo:board-5",
                                  sessionDateKey: Self.dateKey(for: fiveDaysAgo), capturedAt: fiveDaysAgo,
                                  caption: "组合逻辑与德摩根定律"),
                CoursePhotoRecord(courseKey: second.id, kind: .homework, assetLocalIdentifier: "demo:hw-3",
                                  sessionDateKey: Self.dateKey(for: today), capturedAt: today,
                                  caption: "半加器真值表与逻辑表达式"),
                CoursePhotoRecord(courseKey: third.id, kind: .classNotes, assetLocalIdentifier: "demo:board-6",
                                  sessionDateKey: Self.dateKey(for: today), capturedAt: today,
                                  caption: "分部积分公式推导")
            ]
        }

        // Upgrade only the original six demo assets, preserving their IDs, captions and notes.
        if !isEmpty {
            guard let second = all.first(where: { totalPhotoCount(courseKey: $0.id) == 1 }),
                  let third = all.first(where: { totalPhotoCount(courseKey: $0.id) == 0 }) else { return }
            courseNames[third.id] = third.name
            photos += additionalPhotos(second: second, third: third)
            persist()
            return
        }

        let preferred = ["通信原理", "数字电路", "高等数学"].compactMap { name in
            all.first { $0.name == name }
        }
        let courses = preferred + all.filter { !preferred.contains($0) }
        let (c1, c2, c3) = (courses[0], courses[1], courses[2])

        courseNames[c1.id] = c1.name
        courseNames[c2.id] = c2.name
        courseNames[c3.id] = c3.name

        photos = [
            CoursePhotoRecord(courseKey: c1.id, kind: .classNotes, assetLocalIdentifier: "demo:board-1",
                              sessionDateKey: Self.dateKey(for: today), capturedAt: today,
                              caption: "第 6 章 · 调制解调频谱推导板书"),
            CoursePhotoRecord(courseKey: c1.id, kind: .classNotes, assetLocalIdentifier: "demo:board-2",
                              sessionDateKey: Self.dateKey(for: today), capturedAt: today.addingTimeInterval(-600),
                              caption: "正交调制框图与信噪比对比"),
            CoursePhotoRecord(courseKey: c1.id, kind: .classNotes, assetLocalIdentifier: "demo:board-3",
                              sessionDateKey: Self.dateKey(for: twoDaysAgo), capturedAt: twoDaysAgo,
                              caption: "香农公式带宽极限例题"),
            CoursePhotoRecord(courseKey: c1.id, kind: .homework, assetLocalIdentifier: "demo:hw-1",
                              sessionDateKey: Self.dateKey(for: today), capturedAt: today,
                              caption: "习题 6.4 手写推导步骤"),
            CoursePhotoRecord(courseKey: c1.id, kind: .homework, assetLocalIdentifier: "demo:hw-2",
                              sessionDateKey: Self.dateKey(for: fiveDaysAgo), capturedAt: fiveDaysAgo,
                              caption: "第 5 次作业批改订正"),
            CoursePhotoRecord(courseKey: c2.id, kind: .classNotes, assetLocalIdentifier: "demo:board-4",
                              sessionDateKey: Self.dateKey(for: twoDaysAgo), capturedAt: twoDaysAgo,
                              caption: "时序逻辑状态转移图")
        ] + additionalPhotos(second: c2, third: c3)

        notes = [
            CourseFreeNote(
                courseKey: c1.id,
                title: "期末重点与高频考点整理",
                body: "1. 重点复习 AM / DSB / SSB 的解调增益与抗噪声性能。\n2. 课后习题 6.4、6.9 老师强调大题必考。\n3. 下周三实验课记得带 MATLAB 仿真脚本。",
                sessionDateKey: Self.dateKey(for: today),
                isPinned: true,
                createdAt: today,
                updatedAt: today
            ),
            CourseFreeNote(
                courseKey: c1.id,
                title: "课堂推导疑问记录",
                body: "为什么带通白噪声窄带表示中的同相与正交分量互不相关？课后去教三答疑确认一下功率谱对称性条件。",
                sessionDateKey: Self.dateKey(for: twoDaysAgo),
                isPinned: false,
                createdAt: twoDaysAgo,
                updatedAt: twoDaysAgo
            ),
            CourseFreeNote(
                courseKey: c2.id,
                title: "实验二状态机注意事项",
                body: "异步复位信号低电平有效，仿真波形先检查时钟上升沿对齐情况。",
                sessionDateKey: Self.dateKey(for: twoDaysAgo),
                isPinned: false,
                createdAt: twoDaysAgo,
                updatedAt: twoDaysAgo
            )
        ]
        persist()
    }

    func loadThumbnailOrDemo(assetId: String, targetSize: CGSize, contentMode: PHImageContentMode = .aspectFill) async -> UIImage? {
        if isDemo && assetId.hasPrefix("demo:") {
            return Self.renderDemoCardImage(id: assetId, size: targetSize)
        }
        return await photoManager.loadImage(assetId: assetId, targetSize: targetSize, contentMode: contentMode)
    }

    private static func renderDemoCardImage(id: String, size: CGSize) -> UIImage {
        let w = max(240, min(size.width, 900))
        let h = max(240, min(size.height, 900))
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let renderer = UIGraphicsImageRenderer(size: rect.size)
        return renderer.image { ctx in
            let isHomework = id.contains("hw")
            let bg = isHomework ? UIColor(white: 0.94, alpha: 1) : UIColor(red: 0.14, green: 0.16, blue: 0.19, alpha: 1)
            bg.setFill()
            ctx.fill(rect)

            let lineColor = isHomework ? UIColor(white: 0.80, alpha: 1) : UIColor(white: 1.0, alpha: 0.12)
            lineColor.setStroke()
            let grid = UIBezierPath()
            grid.lineWidth = 1
            var y = h * 0.18
            while y < h * 0.90 {
                grid.move(to: CGPoint(x: w * 0.08, y: y))
                grid.addLine(to: CGPoint(x: w * 0.92, y: y))
                y += h * 0.10
            }
            grid.stroke()

            let ink = isHomework ? UIColor(white: 0.16, alpha: 0.9) : UIColor(white: 0.93, alpha: 0.92)
            let label: String = {
                switch id {
                case "demo:board-1": return "S(f) = ½[M(f-fc) + M(f+fc)]\n板书 · 调制频谱"
                case "demo:board-2": return "I/Q 正交解调\nSNR = 2·Si/Ni"
                case "demo:board-3": return "C = B · log₂(1 + S/N)\n香农信道容量"
                case "demo:board-5": return "¬(A ∧ B) = ¬A ∨ ¬B\n德摩根定律"
                case "demo:board-6": return "∫u dv = uv − ∫v du\n分部积分公式"
                case "demo:hw-1": return "习题 6.4\n解：由帕塞瓦尔定理…"
                case "demo:hw-2": return "作业订正 ✓\n功率谱密度验证"
                case "demo:hw-3": return "半加器\nS = A ⊕ B    C = A ∧ B"
                default: return "FSM 状态转移\nS0 → S1 → S2"
                }
            }()
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 6
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: max(14, w * 0.055), weight: .semibold),
                .foregroundColor: ink,
                .paragraphStyle: para
            ]
            label.draw(in: rect.insetBy(dx: w * 0.10, dy: h * 0.22), withAttributes: attrs)
        }
    }
}
