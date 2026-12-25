import SwiftUI

private enum AcademicsTab: String, CaseIterable {
    case timetable = "课表", exams = "考试", grades = "成绩"
}

private enum TimetableStyle: String, CaseIterable {
    case grid = "网格", list = "列表"
}

private enum GradeOrder: String, CaseIterable {
    case original = "默认", score = "分数优先", credit = "学分优先"
}

struct AcademicsView: View {
    @EnvironmentObject private var store: AcademicsStore
    @EnvironmentObject private var tasks: TaskStore
    @Environment(\.openURL) private var openURL

    @State private var tab: AcademicsTab = .timetable
    @State private var timetableStyle: TimetableStyle = .grid
    @State private var showFullWeek = false
    @State private var gradeOrder: GradeOrder = .original
    @State private var showsLogin = false
    @State private var selectedCourse: Course?
    @State private var showsTermCalibration = false
    @State private var showsPortalServices = true
    @State private var showsBoard = false
    @State private var showsPushHelp = false
    @State private var exportedICS: URL?
    @State private var exportNotice: String?

    private var weekCourses: [Course] {
        (store.data.curriculum[store.week] ?? []).sorted {
            if $0.day != $1.day { return $0.day < $1.day }
            if $0.first != $1.first { return $0.first < $1.first }
            return $0.start < $1.start
        }
    }

    private func courseDate(for course: Course) -> Date? {
        guard (1...7).contains(course.day) else { return nil }
        return store.date(forWeek: store.week, weekday: course.day)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 15) {
                    header
                    heroCard

                    if store.active {
                        CampusSegmentedBar(values: AcademicsTab.allCases, selection: $tab) { $0.rawValue }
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
            .background { CampusBackdrop() }
            .refreshable {
                if store.active && !store.isDemoMode {
                    await store.refresh()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showsLogin) {
                JWGLLoginSheet()
            }
            .sheet(item: $selectedCourse) { course in
                CourseDetailSheet(course: course, date: courseDate(for: course))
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
                if weekCourses.contains(where: { $0.day >= 6 }) {
                    showFullWeek = true
                }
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

    // MARK: - Header

    private var header: some View {
        CampusHeader(title: "教务中心", eyebrow: "ACADEMICS · DIRECT") {
            HStack(spacing: 8) {
                if store.active && !store.isDemoMode {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        if store.busy {
                            ProgressView()
                                .frame(width: 44, height: 44)
                                .background { CampusGlass(radius: 22, raised: true) }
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
    }

    // MARK: - Hero Obsidian Card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.active {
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
                    obsidianBadge("周课表网格")
                    obsidianBadge("考试倒计时 · ICS")
                    obsidianBadge("GPA 仪表盘")
                }

                HStack(spacing: 10) {
                    Button { showsLogin = true } label: {
                        Label("登录教务账号", systemImage: "person.badge.key")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button { store.preview() } label: {
                        Text("预览排版")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(.white.opacity(0.14), in: Capsule())
                            .overlay { Capsule().strokeBorder(.white.opacity(0.28)) }
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(alignment: .center) {
                    CampusEyebrow(text: store.isDemoMode ? "DEMO PREVIEW · 示例排版" : "DIRECT CONNECTED · 官方直连")
                    Spacer()
                    if store.isDemoMode {
                        Button("登录账号") { showsLogin = true }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.white, in: Capsule())
                            .buttonStyle(.plain)
                    } else if store.sessionExpired {
                        Button("会话过期 · 重登") { showsLogin = true }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.white, in: Capsule())
                            .buttonStyle(.plain)
                    } else {
                        Text("\(CampusTime.format(.now, "M月d日")) · 第\(store.currentWeek)周")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.white.opacity(0.15), in: Capsule())
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(store.studentName.isEmpty ? "北邮同学" : store.studentName)
                            .font(.title2.bold())
                        Text(store.userNo)
                            .font(.footnote.monospaced())
                            .opacity(0.68)
                    }
                    if !store.data.term.isEmpty {
                        Text("\(store.data.term) · \(CampusTime.format(.now, "M月d日 EEE"))")
                            .font(.footnote)
                            .opacity(0.75)
                    }
                }

                Divider().overlay(.white.opacity(0.16))

                HStack(spacing: 0) {
                    obsidianMetric(value: "\(weekCourses.count)", unit: "节", label: "本周课程")
                    metricDivider
                    obsidianMetric(value: "\(store.data.upcoming.count)", unit: "场", label: "待考科目")
                    metricDivider
                    obsidianMetric(value: store.data.gpa, unit: "", label: "加权绩点")
                }

                if let msg = store.message {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                        Text(msg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption)
                    .opacity(0.82)
                    .padding(.top, 2)
                }
            }
        }
        .obsidian()
    }

    private func obsidianBadge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.7) }
    }

    private func obsidianMetric(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title3.bold().monospacedDigit())
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption)
                        .opacity(0.72)
                }
            }
            Text(label)
                .font(.caption2)
                .opacity(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.16))
            .frame(width: 1, height: 28)
            .padding(.horizontal, 10)
    }

    // MARK: - Module 1: Timetable

    private var timetableModule: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Controls row: Unified Week+Date stepper + Grid/List toggle
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Button {
                        if let idx = store.data.weeks.numbers.firstIndex(of: store.week), idx > 0 {
                            let target = store.data.weeks.numbers[idx - 1]
                            Task { await store.select(target) }
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                            .frame(width: 34, height: 42)
                    }
                    .disabled(store.busy || store.week <= (store.data.weeks.numbers.first ?? 1))

                    Button { showsTermCalibration = true } label: {
                        VStack(spacing: 1) {
                            Text("第 \(store.week) 周")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            Text(store.weekRangeText(store.week))
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("第 \(store.week) 周，\(store.weekRangeText(store.week))，轻点校准校历")

                    Button {
                        if let idx = store.data.weeks.numbers.firstIndex(of: store.week), idx + 1 < store.data.weeks.numbers.count {
                            let target = store.data.weeks.numbers[idx + 1]
                            Task { await store.select(target) }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .frame(width: 34, height: 42)
                    }
                    .disabled(store.busy || store.week >= (store.data.weeks.numbers.last ?? 20))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)
                .background { CampusGlass(radius: 21, raised: true) }

                Spacer(minLength: 4)

                if timetableStyle == .grid {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { showFullWeek.toggle() }
                    } label: {
                        CampusChip(text: showFullWeek ? "七天" : "五天")
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 2) {
                    ForEach(TimetableStyle.allCases, id: \.self) { style in
                        Button {
                            withAnimation(.snappy(duration: 0.22)) { timetableStyle = style }
                        } label: {
                            Image(systemName: style == .grid ? "square.grid.3x3" : "list.bullet")
                                .font(.caption.weight(.semibold))
                                .frame(width: 34, height: 32)
                                .foregroundStyle(timetableStyle == style ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                                .background {
                                    if timetableStyle == style {
                                        Capsule().fill(.primary)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(style.rawValue)
                    }
                }
                .padding(3)
                .background { CampusGlass(radius: 19, raised: true) }
            }

            // Horizontal week quick pills + "回本周" jump pill when viewing another week
            HStack(spacing: 6) {
                if store.week != store.currentWeek {
                    Button {
                        Task { await store.jumpToCurrentWeek() }
                    } label: {
                        Label("回本周", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(.background)
                            .background(.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(store.data.weeks.numbers, id: \.self) { w in
                                Button {
                                    Task { await store.select(w) }
                                } label: {
                                    let isCurrent = w == store.currentWeek
                                    let label = isCurrent ? "第\(w)周·本周" : "\(w)"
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
                    dateForDay: { store.date(forWeek: store.week, weekday: $0) },
                    isToday: { store.isToday(week: store.week, weekday: $0) },
                    onSelect: { selectedCourse = $0 }
                )
            } else {
                TimetableListView(
                    courses: weekCourses,
                    dateForDay: { store.date(forWeek: store.week, weekday: $0) },
                    isToday: { store.isToday(week: store.week, weekday: $0) },
                    onSelect: { selectedCourse = $0 }
                )
            }
        }
    }

    // MARK: - Module 2: Exams

    private var examsModule: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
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
                        CampusChip(text: "全部加待办")
                    }
                    .buttonStyle(.plain)

                    if let file = exportedICS {
                        ShareLink(item: file) {
                            CampusChip(text: "导出日历 .ics", active: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            prepareICS()
                        } label: {
                            CampusChip(text: "导出日历", active: true)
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
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        CampusEyebrow(text: "NEXT EXAM · 最近一场")
                        Spacer()
                        if let left {
                            Text(left <= 0 ? "今天开考" : "还有 \(left) 天")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(.white, in: Capsule())
                        }
                    }
                    Text(next.name)
                        .font(.title3.bold())
                    VStack(alignment: .leading, spacing: 4) {
                        if !next.time.isEmpty {
                            Label(next.time, systemImage: "clock")
                                .font(.subheadline.monospacedDigit())
                        }
                        let meta = [next.place, next.seat.isEmpty ? "" : "座位 \(next.seat)", next.type].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !meta.isEmpty {
                            Label(meta, systemImage: "mappin.and.ellipse")
                                .font(.footnote)
                        }
                    }
                    .opacity(0.82)
                    HStack {
                        AddTaskButton { tasks.addFromExam(exam: next) }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.white, in: Capsule())
                            .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .obsidian()
            }

            if store.data.exams.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.title2.weight(.light))
                        .foregroundStyle(.secondary)
                    Text("本学期暂未查到考试安排")
                        .font(.headline)
                    Text("若教务系统已公布考场，可点下方重新拉取（已自动兼容多组学期参数与字段格式）。")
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
                ForEach(sortedExams) { exam in
                    let left = exam.start.map { CampusTime.days(to: $0) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            Text(exam.name)
                                .font(.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let left {
                                CampusChip(
                                    text: left < 0 ? "已结束" : left == 0 ? "今天" : "剩 \(left) 天",
                                    active: left == 0
                                )
                            }
                        }
                        if !exam.time.isEmpty {
                            Label(exam.time, systemImage: "clock")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 10) {
                            if !exam.place.isEmpty {
                                Label(exam.place, systemImage: "mappin.and.ellipse")
                            }
                            if !exam.seat.isEmpty {
                                Label("座位 \(exam.seat)", systemImage: "chair")
                            }
                            if !exam.type.isEmpty {
                                Text(exam.type)
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                        HStack {
                            Spacer()
                            AddTaskButton { tasks.addFromExam(exam: exam) }
                                .buttonStyle(.plain)
                                .foregroundStyle(.primary)
                        }
                    }
                    .glassCard()
                }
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
            exportNotice = "日历文件已生成，请再次点击「导出日历 .ics」导入系统日历。"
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
            // Obsidian GPA Dashboard
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CampusEyebrow(text: "TERM TRANSCRIPT  /  成绩总览")
                    Spacer()
                    if !store.data.term.isEmpty {
                        Text(store.data.term)
                            .font(.caption2)
                            .opacity(0.72)
                    }
                }

                HStack(alignment: .bottom, spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("加权绩点 GPA")
                            .font(.caption)
                            .opacity(0.7)
                        Text(store.data.gpa)
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        HStack(spacing: 14) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(store.data.average)
                                    .font(.headline.monospacedDigit())
                                Text("加权均分")
                                    .font(.caption2)
                                    .opacity(0.68)
                            }
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.1f", store.data.credits))
                                    .font(.headline.monospacedDigit())
                                Text("总学分")
                                    .font(.caption2)
                                    .opacity(0.68)
                            }
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(store.data.grades.count)")
                                    .font(.headline.monospacedDigit())
                                Text("门数")
                                    .font(.caption2)
                                    .opacity(0.68)
                            }
                        }
                    }
                }
            }
            .obsidian()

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
                    CampusEyebrow(text: "COURSES  /  单科明细")
                    Spacer()
                    ForEach(GradeOrder.allCases, id: \.self) { order in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { gradeOrder = order }
                        } label: {
                            CampusChip(text: order.rawValue, active: gradeOrder == order)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)

                ForEach(sortedGrades) { item in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.name)
                                .font(.headline)
                                .lineLimit(2)
                            HStack(spacing: 6) {
                                if !item.credit.isEmpty { CampusChip(text: "\(item.credit) 学分") }
                                if !item.gpa.isEmpty { CampusChip(text: "绩点 \(item.gpa)") }
                                if !item.type.isEmpty {
                                    Text(item.type)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer(minLength: 8)
                        let high = (Double(item.score) ?? 0) >= 90
                        Text(item.score.isEmpty ? "—" : item.score)
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(high ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                            .background(Color.primary.opacity(high ? 1 : 0.07), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .glassCard()
                }
            }
        }
    }

    // MARK: - Bottom Official Portals & Fallback

    private var campusServicesModule: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                    Divider().padding(.leading, 52)
                    portalRow("第二课堂", detail: "dekt.bupt.edu.cn · 志愿与创新学时", icon: "sparkles") {
                        openURL(URL(string: "https://dekt.bupt.edu.cn/")!)
                    }
                    Divider().padding(.leading, 52)
                    portalRow("北邮统一身份认证", detail: "auth.bupt.edu.cn · 校内门户入口", icon: "person.badge.shield.checkmark") {
                        openURL(URL(string: "https://auth.bupt.edu.cn/authserver/login")!)
                    }
                    Divider().padding(.leading, 52)
                    portalRow("北邮信息差网页版（备用）", detail: "内嵌浏览原站功能与工具", icon: "globe") {
                        showsBoard = true
                    }
                    Divider().padding(.leading, 52)
                    portalRow("原站订阅推送说明", detail: "通过 Safari 主屏幕网页 App 接收通知", icon: "bell") {
                        showsPushHelp = true
                    }
                }
                .background { CampusGlass(radius: 22, raised: true) }
            }
        }
        .padding(.top, 4)
    }

    private func portalRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Weekly Grid Timetable

private struct TimetableGridView: View {
    @Environment(\.colorScheme) private var scheme
    let courses: [Course]
    let days: [Int]
    let monthLabel: String
    let dateForDay: (Int) -> Date
    let isToday: (Int) -> Bool
    let onSelect: (Course) -> Void

    private let maxPeriods = 12
    private let rowHeight: CGFloat = 46
    private let axisWidth: CGFloat = 28
    private let labels = ["一", "二", "三", "四", "五", "六", "日"]

    private func dayNumberText(for date: Date) -> String {
        let dayNum = CampusTime.calendar.component(.day, from: date)
        if dayNum == 1 {
            let monthNum = CampusTime.calendar.component(.month, from: date)
            return "\(monthNum)/1"
        }
        return "\(dayNum)"
    }

    var body: some View {
        VStack(spacing: 8) {
            // Month corner + Weekday & exact Date headers
            HStack(spacing: 4) {
                VStack(spacing: 1) {
                    Text(monthLabel)
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("节")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                .frame(width: axisWidth)

                ForEach(days, id: \.self) { day in
                    let todayFlag = isToday(day)
                    let dayDate = dateForDay(day)
                    VStack(spacing: 2) {
                        Text("周\(labels[day - 1])")
                            .font(.system(size: days.count > 5 ? 10.5 : 11.5, weight: .semibold))
                        Text(dayNumberText(for: dayDate))
                            .font(.system(size: days.count > 5 ? 9.5 : 10.5, weight: todayFlag ? .bold : .medium).monospacedDigit())
                            .opacity(todayFlag ? 0.92 : 0.65)
                    }
                    .foregroundStyle(todayFlag ? (scheme == .dark ? .black : .white) : .primary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(
                        todayFlag ? Color.primary : Color.primary.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
            }

            // Grid Canvas
            HStack(alignment: .top, spacing: 4) {
                VStack(spacing: 0) {
                    ForEach(1...maxPeriods, id: \.self) { period in
                        Text("\(period)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: axisWidth, height: rowHeight)
                    }
                }

                ZStack(alignment: .topLeading) {
                    // Subtle horizontal period lines
                    VStack(spacing: 0) {
                        ForEach(1...maxPeriods, id: \.self) { period in
                            Rectangle()
                                .fill(Color.primary.opacity(period == 4 || period == 8 ? 0.12 : 0.05))
                                .frame(height: 0.7)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: CGFloat(maxPeriods) * rowHeight)

                    // Day columns
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(days, id: \.self) { day in
                            dayColumn(day: day)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background { CampusGlass(radius: 22) }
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
                let darkTile = abs(course.name.hashValue) % 2 == 0

                Button { onSelect(course) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.name)
                            .font(.system(size: days.count > 5 ? 10 : 11.5, weight: .semibold))
                            .lineLimit(span >= 2 ? 3 : 2)
                            .multilineTextAlignment(.leading)
                        if !course.location.isEmpty {
                            Text(course.location)
                                .font(.system(size: days.count > 5 ? 9 : 10))
                                .opacity(0.75)
                                .lineLimit(2)
                        }
                    }
                    .padding(.horizontal, days.count > 5 ? 4 : 6)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
                    .foregroundStyle(tileForeground(darkTile: darkTile))
                    .background(tileBackground(darkTile: darkTile), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(darkTile ? Color.clear : (scheme == .dark ? Color.white.opacity(0.16) : Color.primary.opacity(0.10)), lineWidth: 0.8)
                    }
                }
                .buttonStyle(.plain)
                .offset(y: top)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func tileForeground(darkTile: Bool) -> Color {
        if darkTile { return scheme == .dark ? .black : .white }
        return .primary
    }

    private func tileBackground(darkTile: Bool) -> AnyShapeStyle {
        if darkTile {
            return scheme == .dark
                ? AnyShapeStyle(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing))
                : AnyShapeStyle(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        return AnyShapeStyle(Color.primary.opacity(scheme == .dark ? 0.14 : 0.08))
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(items.first?.weekday ?? "第\(day)天")
                            .font(.headline)
                        if !dateText.isEmpty {
                            Text(dateText)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if todayFlag {
                            CampusChip(text: "今天", active: true)
                        }
                        Spacer()
                        Text("\(items.count) 节")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)

                    ForEach(items) { course in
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
                                .frame(width: 72, alignment: .leading)

                                Rectangle()
                                    .fill(Color.primary.opacity(0.14))
                                    .frame(width: 1.5, height: 34)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(course.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(2)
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
                            .glassCard(13)
                        }
                        .buttonStyle(.plain)
                    }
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
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "COURSE DETAIL · 课程详情")
                        Text(course.name)
                            .font(.title2.bold())
                        let shortDate = date.map { CampusTime.format($0, "M月d日") } ?? ""
                        let summary = [shortDate, course.weekday, course.time, course.location].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !summary.isEmpty {
                            Text(summary)
                                .font(.subheadline)
                                .opacity(0.78)
                        }
                    }
                    .obsidian()

                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { Divider().padding(.horizontal, 14) }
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
                    .background { CampusGlass(radius: 20, raised: true) }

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
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "CALENDAR SYNC · 校历日期同步")
                        Text("当前第 \(store.currentWeek) 周 · \(store.weekRangeText(store.currentWeek))")
                            .font(.title3.bold().monospacedDigit())
                        Text("默认自动读取北邮教务返回的周次日期并按北邮官方校历校验。如需手动微调开学第 1 周的周一，可在下方选择任意一天（系统会自动对齐到该周周一）。")
                            .font(.footnote)
                            .opacity(0.8)
                            .lineSpacing(3)
                    }
                    .obsidian()

                    VStack(alignment: .leading, spacing: 12) {
                        DatePicker("第 1 教学周所在日期", selection: $pickedDate, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .tint(.primary)
                    }
                    .padding(14)
                    .background { CampusGlass(radius: 22, raised: true) }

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
                            .frame(minHeight: 46)
                            .background { CampusGlass(radius: 23, raised: true) }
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
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "SECURITY · 本地加密直连")
                        Text("登录北邮移动教务")
                            .font(.title3.bold())
                        Text("请使用「学号」与「教务系统独立密码」（非统一身份认证密码）。密码在本机经 AES-128 加密后直连 jwglweixin.bupt.edu.cn，勾选记住后仅安全存入本机 Keychain，绝不上传第三方服务器。")
                            .font(.footnote)
                            .opacity(0.8)
                            .lineSpacing(3)
                    }
                    .obsidian()

                    VStack(spacing: 12) {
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
                        .frame(height: 48)
                        .background { CampusGlass(radius: 16, raised: true) }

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
                        .frame(height: 48)
                        .background { CampusGlass(radius: 16, raised: true) }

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
                        .background { CampusGlass(radius: 16) }
                    }

                    if let message = store.message {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.primary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background { CampusGlass(radius: 14) }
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
                            if store.busy { ProgressView().tint(.white) }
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
