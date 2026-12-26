import AVFoundation
import Photos
import PhotosUI
import SwiftUI
import UIKit

enum CourseNotebookTab: Int, CaseIterable, Hashable {
    case classNotes = 0
    case homework = 1
    case freeNotes = 2

    fileprivate var photoKind: CoursePhotoKind? {
        switch self {
        case .classNotes: .classNotes
        case .homework: .homework
        case .freeNotes: nil
        }
    }
}

struct CourseNotebookView: View {
    let course: CourseEntryMeta
    let initialSessionDate: Date
    let courseDetail: Course?
    let initialTab: CourseNotebookTab
    let isModalSheet: Bool

    @EnvironmentObject private var store: CourseNotebookStore
    @EnvironmentObject private var tasks: TaskStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var sessionDate: Date
    @State private var activeTab: CourseNotebookTab
    @State private var showsDate = false
    @State private var showsDetail = false

    init(
        course: CourseEntryMeta,
        initialSessionDate: Date = .now,
        courseDetail: Course? = nil,
        initialTab: CourseNotebookTab = .classNotes,
        isModalSheet: Bool = false
    ) {
        self.course = course
        self.initialSessionDate = initialSessionDate
        self.courseDetail = courseDetail
        self.initialTab = initialTab
        self.isModalSheet = isModalSheet
        _sessionDate = State(initialValue: initialSessionDate)
        _activeTab = State(initialValue: initialTab)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                hero
                CampusUnderlineTabs(values: CourseNotebookTab.allCases, selection: $activeTab, title: tabTitle)
                NotebookStatus()
                if let kind = activeTab.photoKind {
                    CoursePhotoAlbumView(course: course, kind: kind, sessionDate: sessionDate)
                        .id(kind)
                } else {
                    CourseFreeNotesView(course: course, sessionDate: sessionDate)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { CampusBackdrop() }
        .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
        .navigationTitle(course.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if isModalSheet {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showsDate) {
            NotebookDateSheet(date: sessionDate) { sessionDate = $0 }
        }
        .sheet(isPresented: $showsDetail) {
            if let detail = courseDetail { detailSheet(detail) }
        }
        .task(id: activeTab) { await syncAlbum() }
        .refreshable { await syncAlbum() }
    }

    private var activeTermID: String { course.termID ?? store.selectedTermID }

    private func syncAlbum() async {
        if let kind = activeTab.photoKind {
            await store.syncCourseAlbum(courseName: course.name, kind: kind, termID: activeTermID)
        }
    }

    private func tabTitle(_ tab: CourseNotebookTab) -> String {
        let count: Int
        if let kind = tab.photoKind {
            count = store.photoCount(courseKey: course.id, kind: kind, termID: activeTermID)
        } else {
            count = store.noteCount(courseKey: course.id, termID: activeTermID)
        }
        let name = tab.photoKind?.rawValue ?? "随心记"
        return count > 0 ? "\(name) \(count)" : name
    }

    private var hero: some View {
        let credit = course.credit.isEmpty || course.credit.hasSuffix("学分") ? course.credit : "\(course.credit) 学分"
        let subtitle = [course.teacher, course.location, credit].filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(course.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.subheadline).foregroundStyle(CampusPalette.heroMuted(scheme))
                    }
                }
                Spacer(minLength: 0)
                if courseDetail != nil {
                    Button("课程详情") { showsDetail = true }
                        .font(.caption.bold()).fixedSize()
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .background(CampusPalette.heroBadgeBg(scheme), in: Capsule())
                        .contentShape(.interaction, Capsule().inset(by: -6))
                }
            }
            Button { showsDate = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "calendar")
                    Text("记录日期 · \(CampusTime.format(sessionDate, "M月d日 EEE"))")
                    Spacer(minLength: 2)
                    Text("切换").font(.caption.bold())
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 15).frame(minHeight: 42)
                .foregroundStyle(CampusPalette.heroInk(scheme))
                .background(.white.opacity(scheme == .dark ? 0.14 : 0.17), in: Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.30), lineWidth: 0.8) }
            }
        }
        .buttonStyle(.plain)
        .obsidian(18)
    }

    private func detailSheet(_ detail: Course) -> some View {
        let time = [detail.weekday, detail.period, detail.time].filter { !$0.isEmpty }.joined(separator: " · ")
        let rows = [("时间", time), ("教室", detail.location), ("教师", detail.teacher),
                    ("周次", detail.weeks), ("学分", detail.credit), ("课程号", detail.number)]
        return NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(detail.name).font(.title2.bold())
                        Text("记录日期 · \(CampusTime.format(sessionDate, "yyyy年M月d日 EEE"))")
                            .font(.subheadline).opacity(0.76)
                    }
                    .obsidian(18)
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.0) { label, value in
                            if label != "时间" { CampusHairline() }
                            LabeledContent {
                                Text(value.isEmpty ? "待定" : value)
                                    .foregroundStyle(.primary).textSelection(.enabled)
                            } label: {
                                Text(label).foregroundStyle(.secondary)
                            }
                            .font(.subheadline).padding(.vertical, 12)
                        }
                    }
                    .padding(.horizontal, 16)
                    .background { CampusSurface(radius: 20) }
                    AddTaskButton { tasks.addFromCourse(course: detail, date: sessionDate) }
                        .buttonStyle(CampusActionStyle())
                }
                .padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("课程详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("关闭") { showsDetail = false } }
        }
        .presentationDetents([.large])
    }
}

private struct NotebookDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var date: Date
    let select: (Date) -> Void

    init(date: Date, select: @escaping (Date) -> Void) {
        _date = State(initialValue: date)
        self.select = select
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("记录日期", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .environment(\.calendar, CampusTime.calendar)
                    .environment(\.timeZone, CampusTime.calendar.timeZone)
                    .glassCard(10).padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("记录日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("回到今天") { select(.now); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { select(date); dismiss() }
                }
            }
        }
        .tint(CampusPalette.pillFill(scheme))
        .presentationDetents([.height(490), .large])
        .presentationDragIndicator(.visible)
    }
}

private struct NotebookStatus: View {
    @EnvironmentObject private var store: CourseNotebookStore

    var body: some View {
        if let message = store.statusMessage {
            HStack {
                Label(message, systemImage: "exclamationmark.circle")
                Spacer()
                Button("关闭提示", systemImage: "xmark") { store.statusMessage = nil }
                    .labelStyle(.iconOnly).padding(6)
            }
            .font(.footnote).glassCard(12)
        }
    }
}

// MARK: - Course albums

private struct CoursePhotoAlbumView: View {
    let course: CourseEntryMeta
    let kind: CoursePhotoKind
    let sessionDate: Date

    @EnvironmentObject private var store: CourseNotebookStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var camera = false
    @State private var library = false
    @State private var preview: CoursePhotoRecord?
    @State private var busy = false
    @State private var cameraMessage: String?
    @State private var refreshID = UUID()
    @State private var authStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    private var authorization: PHAuthorizationStatus { authStatus }
    private var denied: Bool { authorization == .denied || authorization == .restricted }

    var body: some View {
        let term = course.termID ?? store.selectedTermID
        let groups = store.groupedPhotos(courseKey: course.id, kind: kind, termID: term)
        LazyVStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Button { presentPicker(useCamera: true) } label: {
                    Label("拍照记录", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                }
                Button { presentPicker(useCamera: false) } label: {
                    Label("从相册添加", systemImage: "photo.on.rectangle.angled")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background { CampusGlass(radius: 24, raised: true) }
                }
            }
            .font(.subheadline.bold()).buttonStyle(.plain)
            .disabled(busy || denied)
            albumStatus
            permissionGuide
            if groups.isEmpty && !busy && !store.isSyncing && !denied {
                ContentUnavailableView(kind.emptyTitle, systemImage: kind.icon, description: Text(kind.emptyHint))
                    .glassCard(8)
            }
            ForEach(groups) { group in
                HStack {
                    Text(group.headerTitle).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    CampusChip(text: "\(group.photos.count) 张", small: true).monospacedDigit()
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(group.photos) { photo in
                        Button { preview = photo } label: {
                            CoursePhotoThumbnailCell(photo: photo)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .id("\(group.dateKey)-\(refreshID)")
            }
        }
        .onAppear {
            authStatus = store.photoManager.authorizationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            authStatus = store.photoManager.authorizationStatus()
            CoursePhotoThumbnailCell.cache.removeAllObjects()
            refreshID = UUID()
            // The store already schedules a foreground sync for all known albums.
            if store.photoManager.canRead { store.photoManager.startObserving() }
        }
        .alert("无法拍照", isPresented: Binding(
            get: { cameraMessage != nil }, set: { if !$0 { cameraMessage = nil } }
        )) {
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                Button("前往系统设置", action: openSettings)
            }
            Button("好", role: .cancel) {}
        } message: {
            Text(cameraMessage ?? "")
        }
        .fullScreenCover(isPresented: $camera) {
            CameraCapturePicker { image in
                camera = false
                guard let image else { return }
                busy = true
                Task {
                    defer { busy = false }
                    let saved = await store.saveCapturedPhoto(image, courseName: course.name, kind: kind, sessionDate: sessionDate, termID: course.termID ?? store.selectedTermID)
                    authStatus = store.photoManager.authorizationStatus()
                    if !saved {
                        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $library) {
            PhotoLibraryMultiPicker { results in
                library = false
                guard !results.isEmpty else { return }
                busy = true
                Task {
                    defer { busy = false }
                    await importSelection(results)
                }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $preview) { record in
            CoursePhotoLightbox(record: record)
        }
    }

    private var albumStatus: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(busy ? "正在处理照片…" : "与 iPhone 相册双向同步")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(CoursePhotoLibraryManager.albumTitle(courseName: course.name, kind: kind))
                    .font(.footnote.weight(.semibold))
            }
            Spacer(minLength: 0)
            if store.isSyncing || busy {
                ProgressView().frame(width: 40, height: 40)
            } else {
                Button {
                    Task {
                        if authorization == .notDetermined {
                            let ok = await store.photoManager.requestReadWriteAuthorization()
                            authStatus = store.photoManager.authorizationStatus()
                            guard ok else {
                                refreshID = UUID()
                                return
                            }
                        }
                        await store.syncCourseAlbum(courseName: course.name, kind: kind, termID: course.termID ?? store.selectedTermID)
                    }
                } label: {
                    CampusRoundIcon(icon: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.plain).disabled(denied).accessibilityLabel("同步课程相册")
            }
        }
        .glassCard(13)
    }

    @ViewBuilder private var permissionGuide: some View {
        if denied {
            VStack(alignment: .leading, spacing: 10) {
                Label("需要照片访问权限", systemImage: "photo.badge.exclamationmark").font(.headline)
                Text("请在系统设置中允许访问照片，以便保存、导入和同步课程照片。")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("前往系统设置", action: openSettings).buttonStyle(CampusActionStyle())
            }
            .glassCard()
        } else if authorization == .limited {
            HStack {
                Label("仅同步已授权的照片", systemImage: "info.circle")
                Spacer()
                Button("管理权限", action: openSettings).fontWeight(.semibold)
            }
            .font(.footnote).glassCard(12)
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func presentPicker(useCamera: Bool) {
        guard store.canModifyData else {
            store.statusMessage = "无法读取原有课程笔记数据，请重启应用后再拍照或导入。"
            return
        }
        if useCamera && !UIImagePickerController.isSourceTypeAvailable(.camera) {
            cameraMessage = "此设备没有可用的相机，请使用「从相册添加」。"
            return
        }
        busy = true
        Task {
            defer { busy = false }
            if useCamera {
                guard await AVCaptureDevice.requestAccess(for: .video) else {
                    cameraMessage = "请在系统设置中允许使用相机，或从相册添加照片。"
                    return
                }
            }
            let ok = await store.photoManager.requestReadWriteAuthorization()
            authStatus = store.photoManager.authorizationStatus()
            guard ok else { return }
            if useCamera { camera = true } else { library = true }
        }
    }

    private func importSelection(_ results: [PHPickerResult]) async {
        let assetIds = results.compactMap(\.assetIdentifier)
        var fallbackImages: [UIImage] = []
        // Resume on the main actor before mutating the batch. Never duplicate identified assets.
        for result in results where result.assetIdentifier == nil {
            let image: UIImage? = await withCheckedContinuation { continuation in
                result.itemProvider.loadObject(ofClass: UIImage.self) { @Sendable object, _ in
                    continuation.resume(returning: object as? UIImage)
                }
            }
            if let image { fallbackImages.append(image) }
        }
        await store.importPickedAssets(assetIds, fallbackImages: fallbackImages, courseName: course.name,
                                       kind: kind, sessionDate: sessionDate, termID: course.termID ?? store.selectedTermID)
        let failed = results.count - assetIds.count - fallbackImages.count
        if failed > 0 && store.statusMessage == nil {
            store.statusMessage = "有 \(failed) 张照片无法读取，请重新选择。"
        }
    }
}

private struct CameraCapturePicker: UIViewControllerRepresentable {
    let completion: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraCapturePicker
        init(_ parent: CameraCapturePicker) { self.parent = parent }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.completion(nil) }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.completion(info[.originalImage] as? UIImage)
        }
    }
}

private struct PhotoLibraryMultiPicker: UIViewControllerRepresentable {
    let completion: ([PHPickerResult]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 0
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoLibraryMultiPicker
        init(_ parent: PhotoLibraryMultiPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.completion(results)
        }
    }
}

private struct CoursePhotoThumbnailCell: View {
    @EnvironmentObject private var store: CourseNotebookStore
    @Environment(\.colorScheme) private var scheme
    let photo: CoursePhotoRecord
    @State private var image: UIImage?
    @State private var failed = false

    static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 36 * 1024 * 1024
        return cache
    }()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        Color.clear.aspectRatio(1, contentMode: .fit)
            .background { CampusGlass(radius: 15) }
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
                } else {
                    ProgressView()
                }
            }
            .overlay(alignment: .bottom) {
                if !photo.caption.isEmpty {
                    Text(photo.caption).font(.caption.weight(.medium)).lineLimit(1)
                        .foregroundStyle(CampusPalette.heroInk(scheme))
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.black.opacity(0.54))
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(CampusPalette.border(scheme), lineWidth: 0.7) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(photo.caption.isEmpty ? "\(photo.kind.rawValue)照片" : photo.caption)
            .task(id: photo.assetLocalIdentifier) {
                let id = photo.assetLocalIdentifier
                // Limited access may have changed while a different course was on screen.
                let canCache = id.hasPrefix("demo:") || store.photoManager.authorizationStatus() == .authorized
                if canCache, let cached = Self.cache.object(forKey: id as NSString) {
                    image = cached
                    return
                }
                let loaded = await store.loadThumbnailOrDemo(assetId: id, targetSize: CGSize(width: 420, height: 420),
                                                              contentMode: .aspectFill)
                guard !Task.isCancelled else { return }
                image = loaded
                failed = loaded == nil
                if canCache, let loaded {
                    let cost = loaded.cgImage.map { $0.bytesPerRow * $0.height } ?? 420 * 420 * 4
                    Self.cache.setObject(loaded, forKey: id as NSString, cost: cost)
                }
            }
    }
}

// MARK: - Photo viewer

private struct CoursePhotoLightbox: View {
    @EnvironmentObject private var store: CourseNotebookStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID
    @State private var dating: CoursePhotoRecord?
    @State private var editing: CoursePhotoRecord?
    @State private var caption = ""
    @State private var removalTarget: CoursePhotoRecord?
    @State private var removing = false
    private let courseKey: String
    private let kind: CoursePhotoKind
    private let termID: String?

    init(record: CoursePhotoRecord) {
        courseKey = record.courseKey
        kind = record.kind
        termID = record.termID
        _selection = State(initialValue: record.id)
    }

    var body: some View {
        let photos = store.groupedPhotos(courseKey: courseKey, kind: kind, termID: termID).flatMap(\.photos)
        let index = photos.firstIndex { $0.id == selection }
        VStack(spacing: 8) {
            HStack {
                Text(kind.rawValue).font(.headline)
                if let index {
                    Text("\(index + 1) / \(photos.count)")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                Button { dismiss() } label: { CampusRoundIcon(icon: "xmark") }
                    .accessibilityLabel("关闭预览")
            }
            .padding(.horizontal, 16)
            NotebookStatus().padding(.horizontal, 16)
            TabView(selection: $selection) {
                ForEach(photos) { photo in
                    CoursePhotoPage(photo: photo).tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .disabled(removing)
            if let index {
                controls(photos[index])
                    .disabled(removing)
                    .padding(.horizontal, 12).padding(.bottom, 8)
            }
        }
        .buttonStyle(.plain)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        // The order can change after re-dating, or the current asset can disappear in Photos.
        .onChange(of: photos.map(\.id), initial: true) { previous, current in
            guard !current.isEmpty else { dismiss(); return }
            guard !current.contains(selection) else { return }
            let oldIndex = previous.firstIndex(of: selection) ?? 0
            selection = current[min(oldIndex, current.count - 1)]
        }
        .sheet(item: $dating) { photo in
            NotebookDateSheet(date: photo.sessionDate) { store.updatePhotoSessionDate(photo, newDate: $0) }
        }
        .alert("编辑备注", isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } }
        ), presenting: editing) { photo in
            TextField("添加备注", text: $caption)
            Button("取消", role: .cancel) {}
            Button("保存") {
                store.updatePhotoCaption(photo, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    private func controls(_ photo: CoursePhotoRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button { dating = photo } label: {
                    Label("记录日期 · \(CampusTime.format(photo.sessionDate, "M月d日 EEE"))", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .background(CampusPalette.heroBadgeBg(.dark), in: Capsule())
                }
                Spacer()
                if removing {
                    ProgressView().frame(width: 44, height: 44)
                } else {
                    Button { removalTarget = photo } label: {
                        Image(systemName: "trash").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("删除照片")
                    .confirmationDialog("如何处理这张照片？", isPresented: Binding(
                        get: { removalTarget != nil }, set: { if !$0 { removalTarget = nil } }
                    ), titleVisibility: .visible, presenting: removalTarget) { target in
                        Button("仅从本课程相册移除") { remove(target, deleteFromSystem: false) }
                        Button("从 iPhone 相册彻底删除", role: .destructive) { remove(target, deleteFromSystem: true) }
                        Button("取消", role: .cancel) {}
                    } message: { _ in
                        Text("仅移除会保留 iPhone 图库中的原图。彻底删除会同时从图库和其他相册中移除。")
                    }
                }
            }
            CampusHairline()
            Button {
                caption = photo.caption
                editing = photo
            } label: {
                HStack {
                    Text(photo.caption.isEmpty ? "添加备注" : photo.caption)
                        .multilineTextAlignment(.leading).lineLimit(3)
                    Spacer()
                    Image(systemName: "square.and.pencil")
                }
                .font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background { CampusGlass(radius: 24, floating: true) }
    }

    private func remove(_ photo: CoursePhotoRecord, deleteFromSystem: Bool) {
        removing = true
        Task {
            defer { removing = false }
            await store.removePhotoFromCourse(photo, deleteFromSystem: deleteFromSystem)
        }
    }
}

private struct CoursePhotoPage: View {
    @EnvironmentObject private var store: CourseNotebookStore
    @Environment(\.scenePhase) private var scenePhase
    let photo: CoursePhotoRecord
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                ZoomableCourseImage(image: image)
                    .accessibilityLabel(photo.caption.isEmpty ? "课程照片" : photo.caption)
            } else if failed {
                ContentUnavailableView("无法加载照片", systemImage: "photo",
                                       description: Text("请检查网络连接和照片访问权限。"))
            } else {
                ProgressView()
            }
        }
        .task(id: scenePhase) {
            if scenePhase == .background { image = nil }
            guard scenePhase == .active, image == nil else { return }
            failed = false
            let loaded = await store.loadThumbnailOrDemo(assetId: photo.assetLocalIdentifier,
                                                          targetSize: CGSize(width: 3000, height: 3000),
                                                          contentMode: .aspectFit)
            guard !Task.isCancelled else { return }
            image = loaded
            failed = loaded == nil
        }
        .onDisappear { image = nil }
    }
}

private struct ZoomableCourseImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> PhotoScrollView { PhotoScrollView() }

    func updateUIView(_ view: PhotoScrollView, context: Context) {
        view.display(image)
    }

    final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
        private let picture = UIImageView()
        private var fittedSize: CGSize = .zero

        init() {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 6
            contentInsetAdjustmentBehavior = .never
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            picture.contentMode = .scaleAspectFit
            addSubview(picture)
            let tap = UITapGestureRecognizer(target: self, action: #selector(doubleTap(_:)))
            tap.numberOfTapsRequired = 2
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { nil }

        func display(_ image: UIImage) {
            guard picture.image !== image else { return }
            picture.image = image
            fittedSize = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != fittedSize, !bounds.isEmpty, let image = picture.image else { return }
            fittedSize = bounds.size
            setZoomScale(1, animated: false)
            let fit = min(bounds.width / image.size.width, bounds.height / image.size.height)
            let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            picture.frame = CGRect(origin: .zero, size: size)
            contentSize = size
            centerPicture()
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

        func scrollViewDidZoom(_ scrollView: UIScrollView) { centerPicture() }

        private func centerPicture() {
            picture.center = CGPoint(x: max(bounds.width, contentSize.width) / 2,
                                     y: max(bounds.height, contentSize.height) / 2)
        }

        @objc private func doubleTap(_ gesture: UITapGestureRecognizer) {
            if zoomScale > minimumZoomScale {
                setZoomScale(minimumZoomScale, animated: true)
            } else {
                let point = gesture.location(in: picture)
                let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
                zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                width: size.width, height: size.height), animated: true)
            }
        }
    }
}

// MARK: - Free notes

private struct CourseFreeNotesView: View {
    @EnvironmentObject private var store: CourseNotebookStore
    let course: CourseEntryMeta
    let sessionDate: Date
    @State private var query = ""
    @State private var editing: CourseFreeNote?
    @State private var deleting: CourseFreeNote?

    var body: some View {
        let termID = course.termID ?? store.selectedTermID
        let notes = store.notes(for: course.id, termID: termID)
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = notes.filter {
            term.isEmpty || $0.title.localizedStandardContains(term) || $0.body.localizedStandardContains(term)
        }
        VStack(alignment: .leading, spacing: 16) {
            if !notes.isEmpty {
                CampusSearch(query: $query, prompt: "搜索标题或正文")
            }
            Button {
                query = ""
                editing = store.createNote(courseName: course.name, sessionDate: sessionDate, termID: termID)
            } label: {
                Label("新建随心记", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(CampusActionStyle())

            if notes.isEmpty {
                ContentUnavailableView("还没有随心记", systemImage: "square.and.pencil",
                                       description: Text("记下课堂疑问、解题思路或课后灵感。"))
                    .glassCard(8)
            } else if matches.isEmpty {
                ContentUnavailableView.search(text: term)
            } else {
                section("置顶", notes: matches.filter(\.isPinned))
                section("全部随心记", notes: matches.filter { !$0.isPinned })
            }
        }
        .sheet(item: $editing) { note in
            CourseFreeNoteEditorSheet(note: note)
        }
        .alert("删除随心记？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { note in
            Button("删除", role: .destructive) { store.deleteNote(note.id) }
            Button("取消", role: .cancel) {}
        } message: { note in
            Text("「\(note.displayTitle)」删除后无法恢复。")
        }
    }

    @ViewBuilder private func section(_ title: String, notes: [CourseFreeNote]) -> some View {
        if let first = notes.first {
            VStack(alignment: .leading, spacing: 9) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(notes) { note in
                        if note.id != first.id { CampusHairline().padding(.horizontal, 16) }
                        Button { editing = note } label: {
                            noteRow(note)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(note.isPinned ? "取消置顶" : "置顶", systemImage: note.isPinned ? "pin.slash" : "pin") {
                                store.togglePinNote(note.id)
                            }
                            Button("删除", systemImage: "trash", role: .destructive) { deleting = note }
                        }
                    }
                }
                .background { CampusSurface(radius: 20) }
            }
        }
    }

    private func noteRow(_ note: CourseFreeNote) -> some View {
        let updated = CampusTime.format(note.updatedAt, CampusTime.calendar.isDateInToday(note.updatedAt)
                                        ? "HH:mm" : "M月d日 HH:mm")
        let preview = note.previewText
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if note.isPinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary) }
                Text(note.displayTitle).font(.headline).lineLimit(1)
            }
            if !preview.isEmpty {
                Text(preview).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            HStack {
                CampusChip(text: CampusTime.format(note.sessionDate, "M月d日"), small: true)
                Spacer()
                Text("编辑于 \(updated)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct CourseFreeNoteEditorSheet: View {
    @EnvironmentObject private var store: CourseNotebookStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var note: CourseFreeNote
    @State private var showsDate = false
    @State private var confirmsDeletion = false
    @State private var isDeleted = false
    @FocusState private var focus: Field?

    private enum Field { case title, body }

    init(note: CourseFreeNote) {
        _note = State(initialValue: note)
    }

    private var shareText: String {
        [note.title, note.body]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                NotebookStatus()
                HStack {
                    Button { showsDate = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                            Text(CampusTime.format(note.sessionDate, "M月d日 EEE"))
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background { CampusGlass(radius: 20, raised: true) }
                    }
                    .accessibilityHint("修改记录日期")
                    Spacer(minLength: 4)
                    Button { note.isPinned.toggle() } label: {
                        CampusRoundIcon(icon: note.isPinned ? "pin.fill" : "pin")
                    }
                    .accessibilityLabel(note.isPinned ? "取消置顶" : "置顶")
                    ShareLink(item: shareText) { CampusRoundIcon(icon: "square.and.arrow.up") }
                        .disabled(shareText.isEmpty).accessibilityLabel("分享随心记")
                    Button { confirmsDeletion = true } label: { CampusRoundIcon(icon: "trash") }
                        .accessibilityLabel("删除随心记")
                        .confirmationDialog("删除后无法恢复，确定删除这条随心记？",
                                            isPresented: $confirmsDeletion, titleVisibility: .visible) {
                            Button("删除随心记", role: .destructive) {
                                isDeleted = true
                                store.deleteNote(note.id)
                                dismiss()
                            }
                            Button("取消", role: .cancel) {}
                        }
                }
                .buttonStyle(.plain)
                TextField("标题", text: $note.title)
                    .font(.title.bold()).textFieldStyle(.plain)
                    .focused($focus, equals: .title)
                    .submitLabel(.next).onSubmit { focus = .body }
                    .padding(.top, 6)
                CampusHairline()
                TextEditor(text: $note.body)
                    .font(.body).lineSpacing(5)
                    .focused($focus, equals: .body)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .padding(.horizontal, -5)
            }
            .padding(.horizontal, 20).padding(.top, 10)
            .background { CampusBackdrop() }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .navigationTitle("随心记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .tint(CampusPalette.pillFill(scheme))
        .presentationDetents([.large])
        .sheet(isPresented: $showsDate) {
            NotebookDateSheet(date: note.sessionDate) {
                note.sessionDateKey = CourseNotebookStore.dateKey(for: $0)
            }
        }
        .onAppear {
            if note.title.isEmpty && note.body.isEmpty { focus = .title }
        }
        .onChange(of: note) { _, edited in
            guard !isDeleted else { return }
            store.saveNote(edited)
        }
        .onDisappear {
            guard !isDeleted else { return }
            store.deleteEmptyNoteIfNeeded(note.id)
        }
    }
}
