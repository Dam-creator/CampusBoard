import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @EnvironmentObject private var academics: AcademicsStore
    @EnvironmentObject private var notice: ServiceNoticeStore
    @EnvironmentObject private var intel: CampusIntelStore
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var alerts: CampusNotificationEngine
    @AppStorage("byra.feed.smartSort") private var smartSort = true
    @State private var filters = FeedFilters()
    @State private var sources = ProcessInfo.processInfo.arguments.contains("-preview-sources")
    @State private var showAgent = false
    @State private var options = false
    @State private var searching = false

    private var filtered: Bool {
        var copy = filters
        copy.query = ""
        return copy != FeedFilters()
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 15) {
                        CampusHeader(title: "今日邮苑", eyebrow: "WEEK \(academics.currentWeek)") {
                            Button { showAgent = true } label: { CampusRoundIcon(icon: "sparkles") }
                                .accessibilityLabel("邮苑智脑")
                            Button {
                                withAnimation(.snappy) { searching.toggle(); filters.query = "" }
                            } label: { CampusRoundIcon(icon: searching ? "xmark" : "magnifyingglass") }
                                .accessibilityLabel(searching ? "关闭搜索" : "搜索资讯")
                            Button { options = true } label: { CampusRoundIcon(icon: "slider.horizontal.3", dot: filtered) }
                                .accessibilityLabel("筛选与排序")
                            Button { sources = true } label: {
                                CampusRoundIcon(icon: store.message == nil ? "icloud" : "exclamationmark.icloud")
                            }.accessibilityLabel("服务与数据源")
                        }.buttonStyle(.plain)
                        if searching || !filters.query.isEmpty {
                            CampusSearch(query: $filters.query, prompt: "搜索资讯、学院与正文")
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        if let alert = notice.current {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "megaphone")
                                    .font(.footnote.weight(.semibold))
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(alert.title).font(.subheadline.weight(.semibold))
                                    if !alert.body.isEmpty {
                                        Text(alert.body).font(.footnote).foregroundStyle(.secondary)
                                    }
                                    if let raw = alert.url, let link = secureLink(raw) {
                                        Link("查看详情 ↗", destination: link).font(.caption.weight(.medium))
                                    }
                                }
                                Spacer(minLength: 4)
                                Button { withAnimation(.snappy) { notice.dismiss() } } label: {
                                    Image(systemName: "xmark").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                }.buttonStyle(.plain).accessibilityLabel("关闭公告")
                            }
                            .padding(13)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.08)))
                        }
                        HomeBento()
                        quickFilters.id("demo-feed-anchor")
                        if let message = store.message { Button(message) { sources = true }.font(.footnote) }
                        FeedResults(filters: filters, channel: nil, smartSort: smartSort)
                    }.padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 26)
                }
                .onChange(of: store.entries.count) { _, count in
                    let args = ProcessInfo.processInfo.arguments
                    if count > 2, args.contains("-demo-academics"), args.contains("-demo-scroll-news") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            proxy.scrollTo("demo-feed-anchor", anchor: .top)
                        }
                    }
                }
            }.campusRoot().scrollDismissesKeyboard(.interactively)
            .refreshable {
                await store.refresh()
                let colShort = prefs.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
                await intel.load(
                    grade: profile.grade,
                    college: colShort,
                    major: profile.major,
                    follows: Array(prefs.followedAccounts),
                    force: true
                )
                if let snap = intel.snapshot {
                    alerts.syncIntelAlerts(deadlines: snap.deadlines, alerts: snap.alerts ?? [])
                }
            }
            .sheet(isPresented: $sources) { FeedSourcesView() }
            .sheet(isPresented: $showAgent) { ByraAgentView() }
            .sheet(isPresented: $options) {
                NavigationStack {
                    Form {
                        Picker("时间", selection: $filters.period) { ForEach(FeedPeriod.allCases) { Text($0.rawValue).tag($0) } }
                        Picker("学分与学时", selection: $filters.credit) { ForEach(CreditTag.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        Picker("分组", selection: $filters.group) {
                            Text("全部").tag(ChannelGroup?.none)
                            ForEach(ChannelGroup.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                        }.onChange(of: filters.group) { filters.source = nil }
                        Picker("资讯频道", selection: $filters.source) {
                            Text("全部").tag(String?.none)
                            ForEach(store.channels.filter { filters.group == nil || filters.group == $0.group }) { Text($0.accountName).tag(Optional($0.id)) }
                        }
                        Picker("排序", selection: $filters.newestFirst) { Text("最新优先").tag(true); Text("最早优先").tag(false) }
                    }.scrollContentBackground(.hidden).background { CampusBackdrop() }.navigationTitle("筛选与排序").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("重置") { filters = FeedFilters() } }
                        ToolbarItem(placement: .confirmationAction) { Button("完成") { options = false } }
                    }
                }.presentationDetents([.medium, .large])
            }
        }
    }

    private var quickFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let query = filters.query
                    filters = FeedFilters()
                    filters.query = query
                    smartSort = true
                } label: { CampusChip(text: "✦ 智能", active: !filtered && smartSort) }
                Button {
                    let query = filters.query
                    filters = FeedFilters()
                    filters.query = query
                    smartSort = false
                } label: { CampusChip(text: "最新", active: !filtered && !smartSort) }
                if let primary = prefs.primaryCollege.map(ChannelCatalog.channel) {
                    Button {
                        filters.following = false
                        filters.group = nil
                        filters.source = filters.source == primary.id ? nil : primary.id
                    } label: { CampusChip(text: "★ \(primary.shortName)", active: filters.source == primary.id) }
                }
                Button {
                    filters.following.toggle()
                    filters.source = nil
                    filters.group = nil
                } label: { CampusChip(text: "关注 \(prefs.followedAccounts.count)", active: filters.following) }
                ForEach([FeedTopic.notice, .lecture, .event, .volunteer], id: \.self) { topic in
                    Button { filters.topic = filters.topic == topic ? .all : topic } label: {
                        CampusChip(text: topic.rawValue, active: filters.topic == topic)
                    }
                }
                ForEach([CreditTag.innovation, .labor], id: \.self) { credit in
                    Button { filters.credit = filters.credit == credit ? .all : credit } label: {
                        CampusChip(text: credit.rawValue, active: filters.credit == credit)
                    }
                }
            }.buttonStyle(.plain)
        }.scrollIndicators(.hidden)
    }
}

// Compare full campus-local dates, including across Sunday and Monday.
struct CourseSlot {
    let course: Course
    let start: Date
    let end: Date

    init?(_ course: Course, date: Date) {
        func clock(_ value: String) -> Date? {
            let parts = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
            return CampusTime.calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: date)
        }
        guard (1...7).contains(course.day), let start = clock(course.start) else { return nil }
        self.course = course
        self.start = start
        end = clock(course.end) ?? start.addingTimeInterval(60)
    }
}

private struct HomeBento: View {
    @EnvironmentObject private var academics: AcademicsStore
    @EnvironmentObject private var nav: CampusNavigation
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var tasks: TaskStore
    @Environment(\.colorScheme) private var scheme
    @State private var events: [FeedEntry] = []

    private var focus: FeedEntry? {
        store.entries.first { $0.source == "北京邮电大学" } ?? store.entries.first
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 11) {
                Group {
                    if academics.active {
                        TimelineView(.everyMinute) { context in
                            Button { nav.academics(0) } label: { courseHero(now: context.date) }
                        }
                    } else { newsHero }
                }
                .frame(width: (proxy.size.width - 11) * 1.15 / 2.10)
                VStack(spacing: 11) {
                    Button { nav.academics(1) } label: { examTile }
                    taskTile
                }
            }.buttonStyle(.plain)
        }
        .frame(height: tasks.pending.count >= 3 ? 264 : 248)
        .task(id: store.revision) {
            let entries = store.entries
            let upcoming = await Task.detached(priority: .utility) {
                entries.compactMap { item -> (FeedEntry, Date)? in
                    guard let date = item.events.compactMap(\.start).filter({ $0 >= .now }).min() else { return nil }
                    return (item, date)
                }.sorted { $0.1 < $1.1 }.prefix(2).map(\.0)
            }.value
            if !Task.isCancelled { events = upcoming }
        }
    }

    private func courseHero(now: Date) -> some View {
        let week = academics.currentWeek
        let courses = academics.data.curriculum[week] ?? []
        let upcoming = [week, week + 1].flatMap { w in
            (academics.data.curriculum[w] ?? []).compactMap {
                CourseSlot($0, date: academics.date(forWeek: w, weekday: $0.day))
            }
        }.filter { $0.end > now }.sorted { $0.start < $1.start }
        let slot = upcoming.first
        let live = slot.map { $0.start <= now } ?? false
        let days = slot.map { CampusTime.days(to: $0.start, from: now) } ?? 0
        let today = upcoming.filter { CampusTime.calendar.isDate($0.start, inSameDayAs: now) }
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                CampusEyebrow(text: live ? "IN CLASS" : days > 0 ? "NEXT UP" : "NEXT CLASS")
                Spacer(minLength: 0)
                if let slot {
                    let minutes = Int(ceil(slot.start.timeIntervalSince(now) / 60))
                    HeroBadge(text: live ? "进行中" : days == 0 ? "\(minutes)m" : days == 1 ? "明日" : slot.course.weekday)
                }
            }.lineLimit(1).minimumScaleFactor(0.78)
            if let slot {
                Text(slot.course.name).font(.system(size: 20, weight: .bold)).lineLimit(2).padding(.top, 5)
                Text([slot.course.location, slot.course.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
                let fraction = live ? now.timeIntervalSince(slot.start) / max(1, slot.end.timeIntervalSince(slot.start))
                                    : 1 - slot.start.timeIntervalSince(now) / (days == 0 ? 7200 : 604800)
                GeometryReader { size in
                    Capsule().fill(ink.opacity(0.16))
                        .overlay(alignment: .leading) {
                            Capsule().fill(scheme == .dark ? CampusPalette.pillFill(scheme) : ink)
                                .frame(width: size.size.width * min(1, max(0.08, fraction)))
                        }
                }.frame(height: 3.5)
                HStack {
                    Text(slot.course.time).font(.system(size: 13, weight: .semibold, design: .monospaced))
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.footnote)
                }
                ink.opacity(0.15).frame(height: 0.5)
                HStack(spacing: 4) {
                    Text(today.count > 1 ? "下节 · \(today[1].course.name)" : "本周共 \(courses.count) 节")
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 2)
                    Text(today.count > 1 ? today[1].course.start : CampusTime.format(slot.start, "M.d"))
                        .font(.system(size: 11, design: .monospaced))
                }
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
            } else {
                Text(courses.isEmpty ? "本周暂无课表" : "本周课程 \(courses.count) 节").font(.headline)
                Spacer()
                Text("查看周课表 ↗").font(.subheadline)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).obsidian(17)
    }

    private var newsHero: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let item = focus {
                NavigationLink { FeedDetailView(entry: item) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        CampusEyebrow(text: "FOCUS · \(item.channel.shortName)").lineLimit(1)
                        Text(item.title).font(.system(size: 17.5, weight: .bold)).lineSpacing(3).lineLimit(3)
                        Text([item.stamp, item.events.first?.location ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).contentShape(Rectangle())
                }
            } else {
                CampusEyebrow(text: "FOCUS · BUPT")
                Text(store.isLoading ? "正在同步校园动态" : "北京邮电大学").font(.headline)
                Spacer()
            }
            CampusPalette.heroInk(scheme).opacity(0.2).frame(height: 0.5)
            Button { nav.academics(0) } label: {
                Text("连接北邮教务看课表 →").font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.8).padding(.vertical, 4)
            }
        }.frame(maxHeight: .infinity).obsidian(17)
    }

    private var examTile: some View {
        let active = academics.active
        let data = academics.data
        let exam = data.upcoming.first
        let days = exam?.start.map { CampusTime.days(to: $0) }
        let cutoff = Date.now.addingTimeInterval(-7 * 86400)
        let count = active ? 0 : store.entries.prefix { ($0.date ?? .distantPast) >= cutoff }.count
        let urgency = days == 0 ? "今天" : "待考 \(data.upcoming.count)"
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(active ? "最近考试" : "全站动态").foregroundStyle(.secondary)
                Spacer()
                Text(active ? urgency : "LIVE").monospacedDigit().bold()
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(active ? (days.map(String.init) ?? (exam == nil ? "暂无" : "待定")) : "\(count)")
                    .font(.system(size: 26, weight: .bold)).monospacedDigit()
                Text(active ? (days == nil ? "" : "天") : "篇 / 7 天").foregroundStyle(.secondary)
            }
            Text(active ? (exam.map { $0.name + ($0.seat.isEmpty ? "" : " · 座\($0.seat)") } ?? "暂无考试安排") : "\(store.activeChannelCount) 个活跃频道")
                .foregroundStyle(.secondary)
            CampusHairline()
            Text(active ? "GPA \(data.gpa) · 均分 \(data.average)" : "登录教务同步考试 →")
                .font(.system(size: 11, weight: .semibold)).monospacedDigit()
        }
        .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).glassCard(13)
    }

    private var taskTile: some View {
        let pending = tasks.pending
        return VStack(alignment: .leading, spacing: 3) {
            Button { nav.tab = 4 } label: {
                HStack {
                    Text("待办 DDL").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(pending.count)").monospacedDigit().bold()
                }.frame(height: 22).contentShape(Rectangle())
            }
            if pending.isEmpty {
                if events.isEmpty {
                    Button("暂无待办 · 去添加 +") { nav.tab = 4 }.frame(minHeight: 38)
                }
                ForEach(events) { entry in
                    NavigationLink { FeedDetailView(entry: entry) } label: {
                        Label(entry.title, systemImage: "calendar").lineLimit(1).frame(height: 26)
                    }
                }
            }
            ForEach(pending.prefix(3)) { task in
                Button { tasks.toggle(task) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "circle").font(.system(size: 14))
                        Text(task.title).lineLimit(1).minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        if let date = task.dueDate {
                            Text(taskDueTag(date)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        }
                    }.frame(height: 26).contentShape(Rectangle())
                }.accessibilityLabel("完成\(task.title)")
            }
        }.font(.system(size: 12.5, weight: .medium))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 13).padding(.vertical, 10).background { CampusSurface(radius: 22) }
    }
}

struct FeedResults: View {
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @EnvironmentObject private var tasks: TaskStore
    @EnvironmentObject private var intel: CampusIntelStore
    let filters: FeedFilters
    let channel: Channel?
    var smartSort: Bool = false
    @State private var visible: [FeedEntry] = []
    @State private var pinned: String?
    @State private var revision = -1

    private struct Request: Equatable {
        let revision: Int
        let filters: FeedFilters
        let followed: Set<String>
        let primary: String?
        let smartSort: Bool
        let rankOrder: [String: Int]
    }

    var body: some View {
        let request = Request(
            revision: store.revision,
            filters: filters,
            followed: prefs.followedAccounts,
            primary: prefs.primaryCollege,
            smartSort: smartSort && channel == nil,
            rankOrder: (smartSort && channel == nil) ? intel.homeRankOrder : [:]
        )
        let smartActive = request.smartSort && filters == FeedFilters() && !request.rankOrder.isEmpty
        LazyVStack(alignment: .leading, spacing: 13) {
            if visible.isEmpty && (revision == -1 || (store.isLoading && store.entries.isEmpty)) {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if visible.isEmpty {
                ContentUnavailableView("暂无资讯", systemImage: "newspaper",
                    description: Text(filters.following && prefs.followedAccounts.isEmpty ? "先到频道页关注感兴趣的频道。" : "试试其他关键词或筛选条件。"))
            } else {
                HStack {
                    CampusEyebrow(text: channel?.shortName ?? (smartActive ? "智能优选" : pinned != nil ? "我的学院" : filters.newestFirst ? "校园动态" : "历史动态"))
                    Spacer()
                    Text("全部 \(visible.count) 篇").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(.horizontal, 4).padding(.top, 2)
                ForEach(visible) { entry in
                    NavigationLink { FeedDetailView(entry: entry) } label: {
                        FeedRow(
                            entry: entry,
                            pinned: pinned == entry.id,
                            smartReason: smartActive ? intel.homeRankReason[entry.id] : nil
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("加入待办", systemImage: "plus.circle") { tasks.addFromFeed(entry: entry) }
                        Button("复制标题", systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.title }
                        if let url = entry.url {
                            Link(destination: url) { Label("打开原文", systemImage: "arrow.up.right") }
                        }
                    }
                }
            }
        }.task(id: request) {
            if !filters.query.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            let input = channel.map { store.entries(for: $0) } ?? store.entries
            var result = await Task.detached(priority: .userInitiated) {
                request.filters.apply(input, followed: request.followed)
            }.value
            guard !Task.isCancelled else { return }
            var nextPinned: String? = nil
            if request.smartSort, filters == FeedFilters(), !request.rankOrder.isEmpty {
                let order = request.rankOrder
                result.sort { a, b in
                    let ra = order[a.id] ?? Int.max
                    let rb = order[b.id] ?? Int.max
                    if ra != rb { return ra < rb }
                    return (a.date ?? .distantPast) > (b.date ?? .distantPast)
                }
            } else if channel == nil, filters == FeedFilters(), let primary = request.primary,
               let index = result.firstIndex(where: { $0.source == primary }) {
                let item = result.remove(at: index)
                result.insert(item, at: 0)
                nextPinned = item.id
            }
            if visible.map(\.id) != result.map(\.id) || pinned != nextPinned {
                pinned = nextPinned
                visible = result
            }
            revision = request.revision
        }
    }
}

/// Editorial news-headline Liquid Glass card with generous breathing room and representative cover image underneath.
struct FeedRow: View {
    let entry: FeedEntry
    let pinned: Bool
    var smartReason: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Text(entry.channel.shortName)
                    .font(.system(size: 13.5, weight: .semibold))
                let badgeText: String = {
                    if let smartReason, !smartReason.isEmpty { return "✦ \(smartReason)" }
                    if pinned { return "置顶" }
                    return entry.credits.first?.rawValue ?? entry.topic?.rawValue ?? "动态"
                }()
                CampusChip(
                    text: badgeText,
                    active: smartReason != nil || pinned || !entry.credits.isEmpty,
                    small: true
                ).fixedSize()
                if let event = entry.events.first {
                    let label = event.location.isEmpty ? event.time : event.location
                    if !label.isEmpty { CampusChip(text: label, small: true).layoutPriority(-1) }
                }
                Spacer(minLength: 0)
                Text(entry.stamp)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }.lineLimit(1)

            Text(entry.title)
                .font(.system(size: 17, weight: .semibold))
                .lineSpacing(4)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if !entry.summary.isEmpty {
                Text(entry.summary)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .lineLimit(2)
            }

            if !entry.coverCandidates.isEmpty {
                CampusCoverImage(candidates: entry.coverCandidates, height: 176)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background { CampusSurface(radius: 22) }
        .contentShape(Rectangle())
    }
}
