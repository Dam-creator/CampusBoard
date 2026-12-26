import SwiftUI
import UniformTypeIdentifiers

struct NotebooksHubView: View {
    @EnvironmentObject private var notebooks: CourseNotebookStore
    @EnvironmentObject private var academics: AcademicsStore
    @EnvironmentObject private var nav: CampusNavigation
    @Environment(\.colorScheme) private var scheme

    private struct Destination: Hashable {
        let course: CourseEntryMeta
        var tab: CourseNotebookTab = .classNotes
    }

    @State private var path: [Destination] = []
    @State private var didOpenDemo = false
    @State private var searching = false
    @State private var query = ""
    @State private var showsAddCourse = false
    @State private var courseToDelete: CourseEntryMeta?
    @State private var draggingCourseID: String?

    var body: some View {
        let activeTerm = notebooks.selectedTermID
        let courses = notebooks.allCourses(merging: academics, termID: activeTerm)
        let courseIDs = courses.map(\.id)
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = keyword.isEmpty ? courses : courses.filter { course in
            [course.name, course.teacher, course.location].contains { $0.localizedStandardContains(keyword) }
        }

        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    CampusHeader(title: "课程笔记") {
                        termSwitcherPill

                        Button {
                            withAnimation(.snappy) {
                                searching.toggle()
                                query = ""
                            }
                        } label: {
                            CampusRoundIcon(icon: searching ? "xmark" : "magnifyingglass")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(searching ? "关闭搜索" : "搜索课程")

                        Button { showsAddCourse = true } label: {
                            CampusRoundIcon(icon: "plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("新建自定义课程")
                    }

                    if searching {
                        CampusSearch(query: $query, prompt: "搜索课程名、教师或教室")
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if keyword.isEmpty {
                        overview(termID: activeTerm, courseCount: courses.count)
                    }
                    if let message = notebooks.statusMessage {
                        Label(message, systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if keyword.isEmpty {
                        sortHeader
                    } else {
                        Text("搜索结果 · \(results.count) 门")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 4)
                            .padding(.horizontal, 3)
                    }

                    if results.isEmpty {
                        emptyState(isSearch: !keyword.isEmpty)
                    }
                    ForEach(results) { course in
                        courseRow(course, currentCourseIDs: keyword.isEmpty ? courseIDs : nil)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 26)
            }
            .scrollDismissesKeyboard(.interactively)
            .campusRoot()
            .navigationDestination(for: Destination.self) { destination in
                CourseNotebookView(course: destination.course, initialSessionDate: .now, initialTab: destination.tab)
            }
            .sheet(isPresented: $showsAddCourse) {
                AddCustomCourseSheet {
                    query = ""
                    searching = false
                }
            }
            .confirmationDialog(
                "删除自定义课程？",
                isPresented: Binding(get: { courseToDelete != nil }, set: { if !$0 { courseToDelete = nil } }),
                titleVisibility: .visible,
                presenting: courseToDelete
            ) { course in
                Button("删除「\(course.name)」", role: .destructive) {
                    notebooks.deleteCustomCourse(course.id, termID: activeTerm)
                }
            } message: { _ in
                Text("已有照片和随心记会保留。含有这些记录的课程仍会显示在列表中。")
            }
            .onChange(of: academics.syncToken, initial: true) { _, _ in
                notebooks.absorbCurriculum(from: academics)
            }
            .onChange(of: Set(courseIDs), initial: true) { _, _ in
                notebooks.scheduleSync()
                openDemoIfNeeded(courses.first)
            }
            .onDisappear { draggingCourseID = nil }
        }
    }

    private var termSwitcherPill: some View {
        Menu {
            ForEach(notebooks.availableTermIDs, id: \.self) { termID in
                let stats = notebooks.termStats(for: termID)
                let label = CourseNotebookStore.termDisplayName(termID)
                let isCurrent = termID == notebooks.latestAcademicTermID
                Button {
                    withAnimation(.snappy) { notebooks.selectTerm(termID) }
                } label: {
                    let suffix = isCurrent ? " · 当前" : (stats.courses > 0 ? " · \(stats.courses) 门" : "")
                    if termID == notebooks.selectedTermID {
                        Label("\(label)\(suffix)", systemImage: "checkmark")
                    } else {
                        Text("\(label)\(suffix)")
                    }
                }
            }
            Divider()
            Button {
                withAnimation(.snappy) { _ = notebooks.createNextTerm() }
            } label: {
                Label("开启新学期", systemImage: "calendar.badge.plus")
            }
        } label: {
            HStack(spacing: 4) {
                Text(CourseNotebookStore.termShortName(notebooks.selectedTermID))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .fixedSize()
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background { CampusGlass(radius: 18) }
        }
        .accessibilityLabel("切换学期")
    }

    private var sortHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("全部课程")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                sortButton("照片多→少", mode: .photoCount)
                sortButton("手动排序", mode: .manual)
            }
            Text("长按卡片可拖动排序")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 3)
    }

    private func sortButton(_ title: String, mode: CourseSortMode) -> some View {
        let active = notebooks.sortMode == mode
        return Button {
            withAnimation(.snappy) { notebooks.setSortMode(mode) }
        } label: {
            CampusChip(text: title, active: active, small: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func courseRow(_ course: CourseEntryMeta, currentCourseIDs: [String]?) -> some View {
        let link = NavigationLink(value: Destination(course: course)) {
            NotebookCourseCard(course: course, showsHandle: currentCourseIDs != nil)
        }
        .buttonStyle(.plain)

        return Group {
            if let currentCourseIDs {
                link
                    .onDrag {
                        draggingCourseID = course.id
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        return NSItemProvider(object: course.id as NSString)
                    }
                    .onDrop(of: [UTType.text], delegate: CourseDropDelegate(
                        notebooks: notebooks, draggingCourseID: $draggingCourseID,
                        targetCourse: course, currentCourseIDs: currentCourseIDs
                    ))
            } else {
                link
            }
        }
        .overlay(alignment: .topTrailing) {
            if course.isCustom {
                Button { courseToDelete = course } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除自定义课程「\(course.name)」")
            }
        }
    }

    private func openDemoIfNeeded(_ course: CourseEntryMeta?) {
        let args = ProcessInfo.processInfo.arguments
        guard !didOpenDemo, args.contains("-demo-academics"), args.contains("-demo-open-course"),
              let course else { return }
        var tab = CourseNotebookTab.classNotes
        if let index = args.firstIndex(of: "-demo-notebook-tab"), index + 1 < args.count,
           let value = Int(args[index + 1]), let requested = CourseNotebookTab(rawValue: value) {
            tab = requested
        }
        didOpenDemo = true
        path = [Destination(course: course, tab: tab)]
    }

    private func overview(termID: String, courseCount: Int) -> some View {
        let stats = notebooks.termStats(for: termID)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                metric("课程", courseCount)
                metric("课堂", stats.classPhotos)
                metric("作业", stats.homeworkPhotos)
                metric("随心记", stats.notes)
            }
            if !academics.active {
                Button { nav.tab = 2 } label: {
                    Label("登录教务同步课表", systemImage: "calendar")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(CampusPalette.heroBadgeBg(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .obsidian(20)
    }

    private func metric(_ label: String, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(count)").font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func emptyState(isSearch: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: isSearch ? "magnifyingglass" : "book.pages")
                .font(.title.weight(.light))
                .foregroundStyle(.secondary)
            Text(isSearch ? "没有匹配的课程" : "还没有课程").font(.headline)
            if isSearch {
                Button("清除搜索") { query = "" }
                    .font(.subheadline.weight(.semibold))
            } else {
                Text(academics.active ? "课表中暂无课程，可以手动添加。" : "登录教务同步课表，或手动添加一门课程。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { showsAddCourse = true } label: {
                    Label("新建课程", systemImage: "plus")
                }
                .buttonStyle(CampusActionStyle())
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .glassCard()
    }
}

@MainActor
private struct CourseDropDelegate: DropDelegate {
    let notebooks: CourseNotebookStore
    @Binding var draggingCourseID: String?
    let targetCourse: CourseEntryMeta
    let currentCourseIDs: [String]

    func validateDrop(info: DropInfo) -> Bool {
        draggingCourseID != nil && info.hasItemsConforming(to: [UTType.text])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropEntered(info: DropInfo) {
        guard let dragged = draggingCourseID, dragged != targetCourse.id else { return }
        withAnimation(.snappy(duration: 0.22)) {
            notebooks.moveCourse(draggedId: dragged, to: targetCourse.id, currentOrder: currentCourseIDs)
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingCourseID = nil
        return true
    }
}

private struct NotebookCourseCard: View {
    @EnvironmentObject private var notebooks: CourseNotebookStore
    let course: CourseEntryMeta
    let showsHandle: Bool

    var body: some View {
        let credit = course.credit.isEmpty || course.credit.hasSuffix("学分") ? course.credit : "\(course.credit) 学分"
        let meta = [course.teacher, course.location, credit]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        let term = course.termID ?? notebooks.selectedTermID
        let total = notebooks.totalPhotoCount(courseKey: course.id, termID: term)
        let photos = notebooks.photoCount(courseKey: course.id, kind: .classNotes, termID: term)
        let homework = total - photos
        let notes = notebooks.noteCount(courseKey: course.id, termID: term)
        let date = notebooks.latestActivityDate(courseKey: course.id, termID: term)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(course.name)
                    .font(.system(size: 17, weight: .bold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Label("\(total) 张", systemImage: "photo.on.rectangle")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(total > 0 ? .primary : .secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.primary.opacity(0.06), in: Capsule())
                    .fixedSize()
                    .accessibilityLabel("共 \(total) 张照片")
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.trailing, course.isCustom ? 32 : 0)
            if !meta.isEmpty || date != nil {
                HStack {
                    Text(meta).font(.footnote).lineLimit(1)
                    Spacer(minLength: 0)
                    if let date {
                        Text(CampusTime.calendar.isDateInToday(date) ? "今天" : CampusTime.format(date, "M月d日"))
                            .font(.caption.monospacedDigit())
                            .fixedSize()
                    }
                }
                .foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
                CampusChip(text: "课堂 \(photos) 张", small: true)
                CampusChip(text: "作业 \(homework) 张", small: true)
                CampusChip(text: "随心记 \(notes) 篇", small: true)
                if showsHandle {
                    Spacer(minLength: 0)
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(notebooks.sortMode == .manual ? .secondary : .tertiary)
                        .accessibilityHidden(true)
                }
            }
            .minimumScaleFactor(0.8)
            .padding(.top, 3)
        }
        .padding(16)
        .background { CampusSurface(radius: 20) }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct AddCustomCourseSheet: View {
    @EnvironmentObject private var notebooks: CourseNotebookStore
    @EnvironmentObject private var academics: AcademicsStore
    @Environment(\.dismiss) private var dismiss
    let onAdd: () -> Void

    @State private var name = ""
    @State private var teacher = ""
    @State private var location = ""

    var body: some View {
        let key = CourseNotebookStore.normalizeCourseKey(name)
        let activeTerm = notebooks.selectedTermID
        let duplicate = notebooks.allCourses(merging: academics, termID: activeTerm).contains { $0.id == key }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 0) {
                        TextField("课程名称", text: $name).frame(minHeight: 48)
                        CampusHairline()
                        TextField("任课教师（选填）", text: $teacher).frame(minHeight: 48)
                        CampusHairline()
                        TextField("教室（选填）", text: $location).frame(minHeight: 48)
                    }
                    .autocorrectionDisabled()
                    .padding(.horizontal, 16)
                    .background { CampusSurface(radius: 20) }
                    if duplicate {
                        Text("已有同名课程，可在课程列表中直接打开。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("新建课程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        notebooks.addCustomCourse(name: name, teacher: teacher, location: location, termID: activeTerm)
                        onAdd()
                        dismiss()
                    }
                    .disabled(key.isEmpty || duplicate)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
