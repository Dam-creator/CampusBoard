import SwiftUI

private enum AcademicsTab: Int, CaseIterable {
    case timetable = 0, exams = 1, grades = 2
}

private enum TimetableStyle: String, CaseIterable {
    case grid = "网格", list = "列表"
}

private enum GradeOrder: String, CaseIterable {
    case original = "默认", score = "分数优先", credit = "学分优先"
}

private struct CourseNotebookTarget: Identifiable {
    let id = UUID()
    let course: Course
    let date: Date
    let termID: String

    var meta: CourseEntryMeta {
        CourseEntryMeta(
            id: CourseNotebookStore.normalizeCourseKey(course.name),
            name: course.name.trimmingCharacters(in: .whitespacesAndNewlines),
            teacher: course.teacher,
            location: course.location,
            credit: course.credit,
            isCustom: false,
            termID: termID
        )
    }
}

struct AcademicsView: View {
    @EnvironmentObject private var store: AcademicsStore
    @EnvironmentObject private var notebooks: CourseNotebookStore
    @EnvironmentObject private var tasks: TaskStore
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme

    @Binding var requestedTab: Int?

    @State private var tab: AcademicsTab = .timetable
    @State private var timetableStyle: TimetableStyle = .grid
    @State private var showFullWeek = false
    @State private var gradeOrder: GradeOrder = .original
    @State private var showsLogin = false
    @State private var highlightedCourseID: UUID?
    @State private var notebookTarget: CourseNotebookTarget?
    @State private var detailCourse: Course?
    @State private var showsTermCalibration = false
    @State private var showsPortalServices = true
    @State private var showsBoard = false
    @State private var showsPushHelp = false
    @State private var exportedICS: URL?
    @State private var exportNotice: String?

    init(requestedTab: Binding<Int?> = .constant(nil)) {
        _requestedTab = requestedTab
    }

    private var weekCourses: [Course] {
        (store.data.curriculum[store.week] ?? []).sorted {
            if $0.day != $1.day { return $0.day < $1.day }
            if $0.first != $1.first { return $0.first < $1.first }
            return $0.start < $1.start
        }
    }

    private var activeCourse: Course? {
        if let id = highlightedCourseID, let match = weekCourses.first(where: { $0.id == id }) {
            return match
        }
        let now = Date()
        if store.week == store.currentWeek {
            let todaySlots = weekCourses
                .compactMap { CourseSlot($0, date: store.date(forWeek: store.week, weekday: $0.day)) }
                .filter { $0.end > now }
                .sorted { $0.start < $1.start }
            if let next = todaySlots.first?.course { return next }
        }
        return weekCourses.first
    }

    private func courseDate(for course: Course) -> Date? {
        guard (1...7).contains(course.day) else { return nil }
        return store.date(forWeek: store.week, weekday: course.day)
    }

    private func openNotebook(for course: Course) {
        let termID = CourseNotebookStore.canonicalTermID(from: store.data.term)
        notebookTarget = CourseNotebookTarget(course: course, date: courseDate(for: course) ?? .now, termID: termID)
    }

    private func tabTitle(_ item: AcademicsTab) -> String {
        switch item {
        case .timetable: return "课表"
        case .exams: return store.data.upcoming.isEmpty ? "考试" : "考试 \(store.data.upcoming.count)"
        case .grades: return store.data.gpa == "—" ? "成绩" : "GPA \(store.data.gpa)"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    header

                    if !store.active {
                        loginHeroCard
                    } else {
                        identityStrip
                        CampusUnderlineTabs(values: AcademicsTab.allCases, selection: $tab, title: tabTitle)
                        switch tab {
                        case .timetable: timetableModule
                        case .exams: examsModule
                        case .grades: gradesModule
                        }
                    }

                    campusServicesModule
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 26)
            }
            .campusRoot()
            .refreshable {
                if store.active && !store.isDemoMode {
                    await store.refresh()
                }
            }
            .sheet(isPresented: $showsLogin) {
                JWGLLoginSheet()
            }
            .sheet(item: $detailCourse) { course in
                CourseDetailSheet(course: course, date: courseDate(for: course))
            }
            .sheet(item: $notebookTarget) { target in
                NavigationStack {
                    CourseNotebookView(
                        course: target.meta,
                        initialSessionDate: target.date,
                        courseDetail: target.course,
                        isModalSheet: true
                    )
                }
                .environmentObject(notebooks)
            }
            .sheet(isPresented: $showsTermCalibration) {
                TermStartCalibrationSheet()
            }
            .fullScreenCover(isPresented: $showsBoard) {
                BoardView(initialTab: "notice")
            }
            .sheet(isPresented: $showsPushHelp) {
                SubscriptionHelp()
            }
            .alert("日历导出", isPresented: Binding(get: { exportNotice != nil }, set: { if !$0 { exportNotice = nil } })) {
                Button("好", role: .cancel) { exportNotice = nil }
            } message: {
                Text(exportNotice ?? "")
            }
            .onAppear {
                if store.active { showsPortalServices = false }
                consumeRequestedTab()
            }
            .onChange(of: requestedTab) { _, _ in
                consumeRequestedTab()
            }
            .onChange(of: store.week) { _, _ in
                highlightedCourseID = nil
            }
            .onChange(of: store.active) { _, active in
                showsPortalServices = !active
            }
            .onChange(of: tab) { _, newTab in
                if newTab == .exams && store.active && !store.isDemoMode && store.data.exams.isEmpty && store.examDiagnostic == nil {
                    Task { await store.refreshExamsOnly() }
                }
            }
        }
    }

    private func consumeRequestedTab() {
        guard let req = requestedTab, let target = AcademicsTab(rawValue: req) else { return }
        tab = target
        requestedTab = nil
    }

    // MARK: - Header

    private var header: some View {
        let eyebrow: String? = store.active ? "WEEK \(store.week)" : nil
        return CampusHeader(title: "教务", eyebrow: eyebrow) {
            if store.active && tab == .timetable {
                Button {
                    if let idx = store.data.weeks.numbers.firstIndex(of: store.week), idx > 0 {
                        let target = store.data.weeks.numbers[idx - 1]
                        Task { await store.select(target) }
                    }
                } label: { CampusRoundIcon(icon: "chevron.left") }
                .buttonStyle(.plain)
                .disabled(store.busy || store.week <= (store.data.weeks.numbers.first ?? 1))
                .accessibilityLabel("上一周")

                Button {
                    if let idx = store.data.weeks.numbers.firstIndex(of: store.week), idx + 1 < store.data.weeks.numbers.count {
                        let target = store.data.weeks.numbers[idx + 1]
                        Task { await store.select(target) }
                    }
                } label: { CampusRoundIcon(icon: "chevron.right") }
                .buttonStyle(.plain)
                .disabled(store.busy || store.week >= (store.data.weeks.numbers.last ?? 20))
                .accessibilityLabel("下一周")
            }

            if store.active && !store.isDemoMode {
                Button {
                    Task { await store.refresh() }
                } label: {
                    if store.busy {
                        ProgressView()
                            .frame(width: 36, height: 36)
                            .background { CampusGlass(radius: 18) }
                    } else {
                        CampusRoundIcon(icon: "arrow.clockwise")
                    }
                }
                .buttonStyle(.plain)
                .disabled(store.busy)
                .accessibilityLabel("同步教务数据")
            }

            if store.active {
                Menu {
                    if store.isDemoMode {
                        Button("登录真实教务账号", systemImage: "person.badge.key") { showsLogin = true }
                        Button("校历开学日期设置", systemImage: "calendar.badge.clock") { showsTermCalibration = true }
                        Button("退出示例预览", systemImage: "xmark.circle") { store.logout() }
                    } else {
                        Button("重新登录 / 切换账号", systemImage: "person.badge.key") { showsLogin = true }
                        Button("立即刷新全部数据", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
                        Button("校历开学日期设置", systemImage: "calendar.badge.clock") { showsTermCalibration = true }
                        Divider()
                        Button("退出登录并清除缓存", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            store.logout()
                        }
                    }
                } label: {
                    CampusRoundIcon(icon: "person.crop.circle")
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("教务账号选项")
            } else {
                Button { showsLogin = true } label: { CampusRoundIcon(icon: "person.badge.key") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("登录教务账号")
            }
        }
    }

    // MARK: - Logged-In Compact Identity Strip (Eliminates Double Dark Card Stacking)

    private var identityStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text(store.studentName.isEmpty ? "北邮同学" : store.studentName)
                        .font(.system(size: 14.5, weight: .bold))
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(store.data.term.isEmpty ? "第\(store.currentWeek)周" : "\(store.data.term) · 第\(store.currentWeek)周")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                if store.isDemoMode {
                    Button("登录账号") { showsLogin = true }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                        .buttonStyle(.plain)
                } else if store.sessionExpired {
                    Button("重登") { showsLogin = true }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                        .buttonStyle(.plain)
                } else {
                    Text("直连 ✓")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background { CampusSurface(radius: 16, raised: true) }
            .onTapGesture { showsTermCalibration = true }

            if let msg = store.message {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text(msg).fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - Logged-Out Single Hero Card

    private var loginHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CampusEyebrow(text: "DIRECT · JWGLWEIXIN.BUPT.EDU.CN")
                Spacer()
                Image(systemName: "lock.shield")
                    .font(.footnote.weight(.semibold))
                    .opacity(0.8)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("北邮移动教务直连")
                    .font(.title2.bold())
                Text("直连学校官方教务端口，无任何第三方服务器中转。独立教务密码在本地 AES-128 加密发送，凭据仅保存于本机 Keychain。")
                    .font(.subheadline)
                    .opacity(0.76)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                HeroBadge(text: "周课表网格")
                HeroBadge(text: "考试倒计时 · ICS")
                HeroBadge(text: "GPA 仪表盘")
            }

            HStack(spacing: 10) {
                Button { showsLogin = true } label: {
                    Label("登录教务账号", systemImage: "person.badge.key")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 16/255, green: 17/255, blue: 21/255))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(red: 212/255, green: 215/255, blue: 222/255), in: Capsule())
                }
                .buttonStyle(.plain)

                Button { store.preview() } label: {
                    Text("预览排版")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CampusPalette.heroInk(scheme))
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(.white.opacity(0.14), in: Capsule())
                        .overlay { Capsule().strokeBorder(.white.opacity(0.24)) }
                }
                .buttonStyle(.plain)
            }
        }
        .obsidian(18)
    }

    // MARK: - Module 1: Timetable

    private var timetableModule: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Compact week switcher + 5/7 days + Grid/List toggle
            HStack(spacing: 6) {
                if store.week != store.currentWeek {
                    Button {
                        Task { await store.jumpToCurrentWeek() }
                    } label: {
                        CampusChip(text: "回本周", active: true)
                    }
                    .buttonStyle(.plain)
                }

                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            ForEach(store.data.weeks.numbers, id: \.self) { w in
                                Button {
                                    Task { await store.select(w) }
                                } label: {
                                    let isCurrent = w == store.currentWeek
                                    let label = isCurrent ? "W\(w)·本周" : "W\(w)"
                                    CampusChip(text: label, active: w == store.week)
                                }
                                .buttonStyle(.plain)
                                .id(w)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear { proxy.scrollTo(store.week, anchor: .center) }
                    .onChange(of: store.week) { _, newWeek in
                        withAnimation { proxy.scrollTo(newWeek, anchor: .center) }
                    }
                }

                if timetableStyle == .grid {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { showFullWeek.toggle() }
                    } label: {
                        CampusChip(text: showFullWeek ? "七天" : "五天")
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        timetableStyle = timetableStyle == .grid ? .list : .grid
                    }
                } label: {
                    Image(systemName: timetableStyle == .grid ? "list.bullet" : "square.grid.3x3")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 30)
                        .background(CampusPalette.tonal(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(timetableStyle == .grid ? "切换列表视图" : "切换网格视图")
            }

            if weekCourses.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.title2.weight(.light))
                        .foregroundStyle(.secondary)
                    Text("第 \(store.week) 周（\(store.weekRangeText(store.week))）暂无课程")
                        .font(.headline)
                    Text("可切换其他教学周，或下拉刷新同步最新课表。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .glassCard()
            } else if timetableStyle == .grid {
                TimetableGridView(
                    courses: weekCourses,
                    days: showFullWeek ? Array(1...7) : Array(1...5),
                    monthLabel: store.weekMonthLabel(store.week),
                    highlightedID: activeCourse?.id,
                    selectedID: highlightedCourseID,
                    dateForDay: { store.date(forWeek: store.week, weekday: $0) },
                    isToday: { store.isToday(week: store.week, weekday: $0) },
                    onTap: { course in
                        withAnimation(.snappy(duration: 0.2)) {
                            highlightedCourseID = course.id
                        }
                        openNotebook(for: course)
                    }
                )

                if let selected = activeCourse {
                    floatingCourseBar(selected)
                }
            } else {
                TimetableListView(
                    courses: weekCourses,
                    dateForDay: { store.date(forWeek: store.week, weekday: $0) },
                    isToday: { store.isToday(week: store.week, weekday: $0) },
                    onSelect: openNotebook(for:)
                )
            }
        }
    }

    private func floatingCourseBar(_ course: Course) -> some View {
        HStack(spacing: 8) {
            Button { openNotebook(for: course) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(CampusPalette.ink(scheme))
                            .frame(width: 7.5, height: 7.5)
                        Text([course.name, course.period].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 14.5, weight: .bold))
                            .lineLimit(1)
                        HStack(spacing: 2) {
                            Text("笔记")
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .background(CampusPalette.tonal(scheme), in: Capsule())
                        .fixedSize()
                    }
                    let meta = [course.location, course.teacher, course.credit.isEmpty ? "" : "\(course.credit) 学分"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    Text(meta.isEmpty ? course.time : meta)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开这节课的课堂笔记、作业和随心记")

            Button { detailCourse = course } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("课程详情")

            AddTaskButton(compact: true) {
                tasks.addFromCourse(course: course, date: courseDate(for: course))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(CampusPalette.pillInk(scheme))
            .background(CampusPalette.pillFill(scheme), in: Capsule())
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background { CampusSurface(radius: 20, raised: true, floating: true) }
    }

    // MARK: - Module 2: Exams

    private var examsModule: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                CampusEyebrow(text: "EXAMS · \(store.data.exams.count) 场")
                Spacer()
                if !store.data.exams.isEmpty {
                    Button {
                        var added = 0
                        for exam in store.data.exams {
                            if tasks.addFromExam(exam: exam) { added += 1 }
                        }
                        exportNotice = added > 0 ? "已将 \(added) 场考试添加到本机待办。" : "全部考试已在待办清单中。"
                    } label: {
                        CampusChip(text: "全部加待办", small: true)
                    }
                    .buttonStyle(.plain)

                    if let file = exportedICS {
                        ShareLink(item: file) {
                            CampusChip(text: "导出 .ics", active: true, small: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { prepareICS() } label: {
                            CampusChip(text: "导出 .ics", active: true, small: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 2)
            .onAppear { prepareICSIfPossible() }
            .onChange(of: store.data.exams.count) { _, _ in prepareICSIfPossible() }

            if let next = store.data.upcoming.first {
                let left = next.start.map { CampusTime.days(to: $0) }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        CampusEyebrow(text: "NEXT EXAM · 最近一场")
                        Spacer()
                        if !next.seat.isEmpty {
                            HeroBadge(text: "SEAT \(next.seat)")
                        }
                    }

                    if let left {
                        Text(left <= 0 ? "今天开考" : "还有 \(left) 天")
                            .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                    }

                    Text([next.name, next.type.isEmpty ? "" : "（\(next.type)）"].joined())
                        .font(.system(size: 16, weight: .bold))

                    let meta = [next.time, next.place].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.system(size: 11.5, design: .monospaced))
                            .opacity(0.72)
                    }

                    HStack(spacing: 8) {
                        AddTaskButton(compact: true) { tasks.addFromExam(exam: next) }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(CampusPalette.heroBadgeInk(scheme))
                            .background(CampusPalette.heroBadgeBg(scheme), in: Capsule())
                            .buttonStyle(.plain)

                        if let file = exportedICS {
                            ShareLink(item: file) {
                                Text("导出日历 .ics")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .overlay { Capsule().strokeBorder(CampusPalette.heroInk(scheme).opacity(0.24)) }
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .padding(.top, 4)
                }
                .obsidian(18)
            }

            if store.data.exams.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.title2.weight(.light))
                        .foregroundStyle(.secondary)
                    Text("本学期暂未查到考试安排")
                        .font(.headline)
                    Text("若教务系统已公布考场，可点下方重新拉取。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if !store.isDemoMode {
                        Button {
                            Task { await store.refreshExamsOnly() }
                        } label: {
                            Label(store.busy ? "正在查询…" : "重新查询考试", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(CampusActionStyle())
                        .disabled(store.busy)
                    }
                    if let diag = store.examDiagnostic, !diag.isEmpty {
                        DisclosureGroup("接口排查信息") {
                            Text(diag)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .padding(.top, 4)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity)
                .glassCard()
            } else {
                let sortedExams = store.data.exams.sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
                VStack(spacing: 0) {
                    ForEach(Array(sortedExams.enumerated()), id: \.element.id) { index, exam in
                        if index > 0 { CampusHairline().padding(.horizontal, 14) }
                        let left = exam.start.map { CampusTime.days(to: $0) }
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(exam.name)
                                    .font(.system(size: 16, weight: .semibold))
                                let shortTime = exam.time.replacingOccurrences(of: #"^\d{4}-"#, with: "", options: .regularExpression)
                                let detail = [shortTime, exam.place, exam.seat.isEmpty ? "" : "座\(exam.seat)"]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · ")
                                if !detail.isEmpty {
                                    Text(detail)
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 6)
                            if let left {
                                CampusChip(
                                    text: left < 0 ? "已结束" : left == 0 ? "今天" : "剩 \(left) 天",
                                    active: left == 0,
                                    small: true
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                        .contextMenu {
                            Button("加入待办", systemImage: "plus.circle") {
                                tasks.addFromExam(exam: exam)
                            }
                        }
                    }
                }
                .background { CampusSurface(radius: 20) }
            }
        }
    }

    private func prepareICSIfPossible() {
        guard !store.data.exams.isEmpty else { exportedICS = nil; return }
        exportedICS = try? ExamICSBuilder.write(store.data.exams)
    }

    private func prepareICS() {
        guard !store.data.exams.isEmpty else {
            exportNotice = "当前没有可导出的考试安排。"
            return
        }
        do {
            exportedICS = try ExamICSBuilder.write(store.data.exams)
            exportNotice = "日历文件已生成，请再次点击「导出 .ics」导入系统日历。"
        } catch {
            exportNotice = "生成日历文件失败，请重试。"
        }
    }

    // MARK: - Module 3: Grades

    private var sortedGrades: [Grade] {
        switch gradeOrder {
        case .original: return store.data.grades
        case .score: return store.data.grades.sorted { (Double($0.score) ?? -1) > (Double($1.score) ?? -1) }
        case .credit: return store.data.grades.sorted { (Double($0.credit) ?? -1) > (Double($1.credit) ?? -1) }
        }
    }

    private var gradesModule: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Single Sculptural GPA Hero Dashboard with Score Distribution Bar Chart
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    CampusEyebrow(text: "WEIGHTED GPA · 成绩总览")
                    Spacer()
                    Text("\(String(format: "%.1f", store.data.credits)) 学分")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .opacity(0.76)
                }

                HStack(alignment: .bottom, spacing: 16) {
                    Text(store.data.gpa)
                        .font(.system(size: 40, weight: .bold, design: .monospaced).monospacedDigit())
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("加权均分 \(store.data.average)")
                        Text("已出 \(store.data.grades.count) 门课程")
                    }
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .opacity(0.78)
                }

                if !store.data.grades.isEmpty {
                    let bars = Array(store.data.grades.prefix(8))
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(bars) { item in
                            let val = Double(item.score) ?? 75
                            let ratio = min(1.0, max(0.22, (val - 50) / 50))
                            let high = val >= 90
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(high
                                      ? (scheme == .dark ? CampusPalette.pillFill(scheme) : Color.white)
                                      : Color.white.opacity(0.20))
                                .frame(height: 36 * ratio)
                        }
                    }
                    .frame(height: 38, alignment: .bottom)
                    .padding(.top, 4)
                }
            }
            .obsidian(18)

            if store.data.grades.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.title2.weight(.light))
                        .foregroundStyle(.secondary)
                    Text("当前学期暂无已公布成绩")
                        .font(.headline)
                    Text("出分后下拉刷新即可实时查看单科分数与加权绩点。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .glassCard()
            } else {
                HStack(spacing: 6) {
                    CampusEyebrow(text: "COURSES · 单科明细")
                    Spacer()
                    ForEach(GradeOrder.allCases, id: \.self) { order in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { gradeOrder = order }
                        } label: {
                            CampusChip(text: order.rawValue, active: gradeOrder == order, small: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)

                VStack(spacing: 0) {
                    ForEach(Array(sortedGrades.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { CampusHairline().padding(.horizontal, 14) }
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.system(size: 16, weight: .semibold))
                                    .lineLimit(1)
                                let meta = [
                                    item.credit.isEmpty ? "" : "\(item.credit) 学分",
                                    item.gpa.isEmpty ? "" : "绩点 \(item.gpa)",
                                    item.type
                                ].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !meta.isEmpty {
                                    Text(meta)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(item.score.isEmpty ? "—" : item.score)
                                .font(.system(size: 23, weight: .bold, design: .monospaced).monospacedDigit())
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                }
                .background { CampusSurface(radius: 20) }
            }
        }
    }

    // MARK: - Bottom Official Portals & Fallback

    private var campusServicesModule: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { showsPortalServices.toggle() }
            } label: {
                HStack {
                    CampusEyebrow(text: "CAMPUS PORTALS · 更多校内服务")
                    Spacer()
                    Image(systemName: showsPortalServices ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsPortalServices {
                VStack(spacing: 0) {
                    portalRow("云邮教学空间", detail: "ucloud.bupt.edu.cn · 课件与作业", icon: "cloud") {
                        openURL(URL(string: "https://ucloud.bupt.edu.cn/")!)
                    }
                    CampusHairline().padding(.leading, 54)
                    portalRow("第二课堂", detail: "dekt.bupt.edu.cn · 志愿与创新学时", icon: "sparkles") {
                        openURL(URL(string: "https://dekt.bupt.edu.cn/")!)
                    }
                    CampusHairline().padding(.leading, 54)
                    portalRow("北邮统一身份认证", detail: "auth.bupt.edu.cn · 校内门户入口", icon: "person.badge.shield.checkmark") {
                        openURL(URL(string: "https://auth.bupt.edu.cn/authserver/login")!)
                    }
                    CampusHairline().padding(.leading, 54)
                    portalRow("北邮信息差网页版（备用）", detail: "内嵌浏览原站功能与工具", icon: "globe") {
                        showsBoard = true
                    }
                    CampusHairline().padding(.leading, 54)
                    portalRow("原站订阅推送说明", detail: "通过 Safari 主屏幕网页 App 接收通知", icon: "bell") {
                        showsPushHelp = true
                    }
                }
                .background { CampusSurface(radius: 20) }
            }
        }
        .padding(.top, 2)
    }

    private func portalRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 32, height: 32)
                    .background(CampusPalette.tonal(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Weekly Grid Timetable (Pure 3-Tier Monochrome)

private struct TimetableGridView: View {
    @Environment(\.colorScheme) private var scheme
    let courses: [Course]
    let days: [Int]
    let monthLabel: String
    let highlightedID: UUID?
    let selectedID: UUID?
    let dateForDay: (Int) -> Date
    let isToday: (Int) -> Bool
    let onTap: (Course) -> Void

    private var maxPeriods: Int {
        max(10, courses.map { max($0.last, inferredStart($0) + 1) }.max() ?? 10)
    }
    private let rowHeight: CGFloat = 36
    private let axisWidth: CGFloat = 35
    private let labels = ["一", "二", "三", "四", "五", "六", "日"]

    private static let buptPeriodStartTimes: [Int: String] = [
        1: "08:00", 2: "08:50", 3: "09:50", 4: "10:40",
        5: "13:00", 6: "13:50", 7: "14:50", 8: "15:40",
        9: "18:30", 10: "19:20", 11: "20:10", 12: "21:00",
        13: "21:45", 14: "22:30"
    ]

    private var periodStartTimes: [Int: String] {
        var map = Self.buptPeriodStartTimes
        for course in courses {
            if course.first > 0, !course.start.isEmpty {
                let hhmm = String(course.start.prefix(5))
                if hhmm.contains(":") { map[course.first] = hhmm }
            }
        }
        return map
    }

    private func dayNumberText(for date: Date) -> String {
        let dayNum = CampusTime.calendar.component(.day, from: date)
        if dayNum == 1 {
            let monthNum = CampusTime.calendar.component(.month, from: date)
            return "\(monthNum)/1"
        }
        return "\(dayNum)"
    }

    private enum TileTier { case primary, mid, subtle }

    private func tier(for course: Course) -> TileTier {
        if course.id == highlightedID { return .primary }
        if isToday(course.day) { return .primary }
        if abs(course.name.hashValue) % 2 == 0 { return .mid }
        return .subtle
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 4) {
                Text(monthLabel)
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: axisWidth)

                ForEach(days, id: \.self) { day in
                    let todayFlag = isToday(day)
                    let dayDate = dateForDay(day)
                    VStack(spacing: 1.5) {
                        Text(labels[day - 1])
                            .font(.system(size: days.count > 5 ? 10 : 11, weight: .bold))
                        Text(dayNumberText(for: dayDate))
                            .font(.system(size: days.count > 5 ? 9 : 10, weight: todayFlag ? .bold : .medium).monospacedDigit())
                            .opacity(todayFlag ? 0.9 : 0.65)
                    }
                    .foregroundStyle(todayFlag ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(
                        todayFlag ? CampusPalette.pillFill(scheme) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                }
            }

            HStack(alignment: .top, spacing: 4) {
                let starts = periodStartTimes
                VStack(spacing: 0) {
                    ForEach(1...maxPeriods, id: \.self) { period in
                        VStack(spacing: 1) {
                            Text("\(period)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.75))
                            if let time = starts[period] {
                                Text(time)
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary.opacity(0.78))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                        .frame(width: axisWidth, height: rowHeight)
                    }
                }

                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        ForEach(1...maxPeriods, id: \.self) { period in
                            Rectangle()
                                .fill(CampusPalette.hairline(scheme).opacity(period == 4 || period == 8 ? 1.6 : 0.8))
                                .frame(height: 0.6)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: CGFloat(maxPeriods) * rowHeight)

                    HStack(alignment: .top, spacing: 4) {
                        ForEach(days, id: \.self) { day in
                            dayColumn(day: day)
                        }
                    }
                }
            }
        }
        .padding(11)
        .background { CampusSurface(radius: 20) }
    }

    private func dayColumn(day: Int) -> some View {
        let dayCourses = courses.filter { $0.day == day }
        return ZStack(alignment: .top) {
            Color.clear.frame(height: CGFloat(maxPeriods) * rowHeight)
            ForEach(dayCourses) { course in
                let start = max(1, min(maxPeriods, course.first > 0 ? course.first : inferredStart(course)))
                let end = max(start, min(maxPeriods, course.last >= start ? course.last : start + 1))
                let span = CGFloat(end - start + 1)
                let top = CGFloat(start - 1) * rowHeight + 2
                let height = max(36, span * rowHeight - 4)
                let tileTier = tier(for: course)
                let selected = selectedID == course.id

                Button { onTap(course) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.name)
                            .font(.system(size: days.count > 5 ? 10 : 11.5, weight: .bold))
                            .lineLimit(span >= 2 ? 3 : 2)
                            .minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if !course.location.isEmpty {
                            Text(course.location)
                                .font(.system(size: days.count > 5 ? 8.5 : 10))
                                .opacity(0.75)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .padding(.horizontal, days.count > 5 ? 4 : 6)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
                    .foregroundStyle(tileForeground(tileTier))
                    .background(tileBackground(tileTier), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(tileBorder(tileTier), lineWidth: tileTier == .primary && scheme == .dark ? 0.9 : 0.7)
                        if selected {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .inset(by: 2)
                                .strokeBorder(CampusPalette.heroInk(scheme).opacity(0.65), lineWidth: 1.2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint("打开这节课的课堂笔记、作业和随心记")
                .offset(y: top)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func tileForeground(_ tier: TileTier) -> Color {
        switch tier {
        case .primary:
            return CampusPalette.heroInk(scheme)
        case .mid:
            return CampusPalette.ink(scheme)
        case .subtle:
            return scheme == .dark ? CampusPalette.ink(scheme).opacity(0.76) : CampusPalette.ink(scheme)
        }
    }

    private func tileBackground(_ tier: TileTier) -> AnyShapeStyle {
        switch tier {
        case .primary:
            return scheme == .dark
                ? AnyShapeStyle(CampusPalette.primaryTileDark)
                : AnyShapeStyle(CampusPalette.carbon)
        case .mid:
            return AnyShapeStyle(CampusPalette.core(scheme))
        case .subtle:
            return AnyShapeStyle(CampusPalette.surface(scheme))
        }
    }

    private func tileBorder(_ tier: TileTier) -> Color {
        switch tier {
        case .primary:
            return scheme == .dark ? .white.opacity(0.24) : .clear
        case .mid:
            return scheme == .dark ? .white.opacity(0.10) : .clear
        case .subtle:
            return CampusPalette.border(scheme)
        }
    }

    private func inferredStart(_ course: Course) -> Int {
        guard let hour = Int(course.start.prefix(2)) else { return 1 }
        switch hour {
        case ..<9: return 1
        case 9..<12: return 3
        case 12..<14: return 5
        case 14..<17: return 7
        case 17..<19: return 9
        default: return 10
        }
    }
}

// MARK: - List Timetable

private struct TimetableListView: View {
    let courses: [Course]
    let dateForDay: (Int) -> Date
    let isToday: (Int) -> Bool
    let onSelect: (Course) -> Void

    private var groupedDays: [Int] {
        Array(Set(courses.map(\.day))).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(groupedDays, id: \.self) { day in
                let items = courses.filter { $0.day == day }
                let todayFlag = (1...7).contains(day) ? isToday(day) : false
                let dateText = (1...7).contains(day) ? CampusTime.format(dateForDay(day), "M月d日") : ""
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(items.first?.weekday ?? "第\(day)天")
                            .font(.subheadline.bold())
                        if !dateText.isEmpty {
                            Text(dateText)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if todayFlag {
                            CampusChip(text: "今天", active: true, small: true)
                        }
                        Spacer()
                        Text("\(items.count) 节")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, course in
                            if index > 0 { CampusHairline().padding(.horizontal, 14) }
                            Button { onSelect(course) } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(course.period.isEmpty ? "课程" : course.period)
                                            .font(.caption.weight(.bold).monospacedDigit())
                                        if !course.time.isEmpty {
                                            Text(course.time)
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 68, alignment: .leading)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(course.name)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        Text([course.location, course.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background { CampusSurface(radius: 18) }
                }
            }
        }
    }
}

// MARK: - Course Detail Sheet

private struct CourseDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tasks: TaskStore
    let course: Course
    let date: Date?

    private var dateLabel: String {
        date.map { CampusTime.format($0, "yyyy年M月d日") } ?? ""
    }

    private var rows: [(String, String)] {
        [
            ("日期", [dateLabel, course.weekday].filter { !$0.isEmpty }.joined(separator: " · ")),
            ("时间", [course.period, course.time].filter { !$0.isEmpty }.joined(separator: " · ")),
            ("教室", course.location),
            ("教师", course.teacher),
            ("周次", course.weeks),
            ("类型", course.type),
            ("学分", course.credit.isEmpty ? "" : "\(course.credit) 学分"),
            ("课程号", course.number)
        ].filter { !$0.1.isEmpty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "COURSE DETAIL · 课程详情")
                        Text(course.name)
                            .font(.title2.bold())
                        let shortDate = date.map { CampusTime.format($0, "M月d日") } ?? ""
                        let summary = [shortDate, course.weekday, course.time, course.location].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !summary.isEmpty {
                            Text(summary)
                                .font(.subheadline)
                                .opacity(0.76)
                        }
                    }
                    .obsidian(18)

                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { CampusHairline().padding(.horizontal, 14) }
                            HStack(alignment: .top, spacing: 12) {
                                Text(row.0)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 56, alignment: .leading)
                                Text(row.1)
                                    .font(.subheadline.weight(.medium))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                    }
                    .background { CampusSurface(radius: 20) }

                    AddTaskButton { tasks.addFromCourse(course: course, date: date) }
                        .buttonStyle(CampusActionStyle())
                        .frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("课程信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("关闭") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Term Calendar Date Calibration Sheet

private struct TermStartCalibrationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AcademicsStore
    @State private var pickedDate = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "CALENDAR SYNC · 校历日期同步")
                        Text("当前第 \(store.currentWeek) 周 · \(store.weekRangeText(store.currentWeek))")
                            .font(.title3.bold().monospacedDigit())
                        Text("默认自动读取北邮教务返回的周次日期并按北邮官方校历校验。如需手动微调开学第 1 周的周一，可在下方选择任意一天（系统会自动对齐到该周周一）。")
                            .font(.footnote)
                            .opacity(0.78)
                            .lineSpacing(3)
                    }
                    .obsidian(18)

                    VStack(alignment: .leading, spacing: 12) {
                        DatePicker("第 1 教学周所在日期", selection: $pickedDate, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .tint(.primary)
                    }
                    .padding(14)
                    .background { CampusSurface(radius: 20) }

                    HStack(spacing: 10) {
                        Button("保存校准") {
                            store.setTermStart(pickedDate)
                            dismiss()
                        }
                        .buttonStyle(CampusActionStyle())
                        .frame(maxWidth: .infinity)

                        if store.customTermStart != nil {
                            Button("恢复自动") {
                                store.resetTermStart()
                                pickedDate = store.resolvedTermStart
                            }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background { CampusSurface(radius: 22) }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("校历日期同步")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("关闭") { dismiss() } }
            .onAppear { pickedDate = store.resolvedTermStart }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Direct JWGL Login Sheet

private struct JWGLLoginSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AcademicsStore

    @State private var userNo = ""
    @State private var password = ""
    @State private var remember = true
    @State private var revealPassword = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "SECURITY · 本地加密直连")
                        Text("登录北邮移动教务")
                            .font(.title3.bold())
                        Text("请使用「学号」与「教务系统独立密码」（非统一身份认证密码）。密码在本机经 AES-128 加密后直连 jwglweixin.bupt.edu.cn，勾选记住后仅安全存入本机 Keychain，绝不上传第三方服务器。")
                            .font(.footnote)
                            .opacity(0.78)
                            .lineSpacing(3)
                    }
                    .obsidian(18)

                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "person")
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            TextField("学号", text: $userNo)
                                .keyboardType(.asciiCapable)
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background { CampusSurface(radius: 15) }

                        HStack(spacing: 10) {
                            Image(systemName: "key")
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            if revealPassword {
                                TextField("独立教务密码", text: $password)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            } else {
                                SecureField("独立教务密码", text: $password)
                                    .textContentType(.password)
                            }
                            Button {
                                revealPassword.toggle()
                            } label: {
                                Image(systemName: revealPassword ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background { CampusSurface(radius: 15) }

                        Toggle(isOn: $remember) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("记住密码并自动续期")
                                    .font(.subheadline.weight(.medium))
                                Text("通过 iOS 系统 Keychain 加密保存在本机")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background { CampusSurface(radius: 15) }
                    }

                    if let message = store.message {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background { CampusSurface(radius: 14) }
                    }

                    Button {
                        Task {
                            let ok = await store.login(userNo.trimmingCharacters(in: .whitespacesAndNewlines), password, remember: remember)
                            if ok {
                                dismiss()
                                await store.refresh()
                            }
                        }
                    } label: {
                        HStack {
                            if store.busy { ProgressView() }
                            Text(store.busy ? "正在直连北邮教务…" : "登录并同步教务")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CampusActionStyle())
                    .disabled(store.busy || userNo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                }
                .padding(16)
            }
            .background { CampusBackdrop() }
            .navigationTitle("教务登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                if userNo.isEmpty && !store.isDemoMode {
                    userNo = store.userNo
                }
            }
        }
        .presentationDetents([.large])
    }
}
