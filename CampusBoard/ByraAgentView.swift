import SwiftUI

// MARK: - Server Intelligence Payload Models (Dual-Model BGE-small-zh + Qwen2.5-0.5B)

struct CampusIntelFeed: Codable {
    struct Stats: Codable {
        let total_articles: Int
        let recent_7d: Int
        let deadline_count: Int
        let cluster_count: Int
    }

    struct BriefItem: Codable, Identifiable {
        let id: String
        let title: String
        let account: String
        let date: String
        let score: Double
        let summary: String
        let alert_copy: String?
        let audience: String?
        let audience_label: String?
        let reason: String?
        let url: String
        let deadline: String
        let days_left: Int?
        let tags: [String]
        let cluster_id: String
    }

    struct Briefing: Codable {
        let top_picks: [BriefItem]
        let by_college: [String: [BriefItem]]?
    }

    struct DeadlineItem: Codable, Identifiable {
        let id: String
        let title: String
        let account: String
        let deadline: String
        let days_left: Int
        let urgency: String
        let action: String
        let credit: String
        let audience: String?
        let audience_label: String?
        let alert_copy: String?
        let reason: String?
        let relevant: Bool?
        let url: String
        let tags: [String]
    }

    struct TimelineNode: Codable, Identifiable {
        let id: String
        let date: String
        let account: String
        let title: String
        let url: String
        let summary: String
    }

    struct EventCluster: Codable, Identifiable {
        let id: String
        let topic: String
        let count: Int
        let account_count: Int
        let accounts: [String]
        let latest_date: String
        let tags: [String]
        let timeline: [TimelineNode]
    }

    struct HomeRank: Codable {
        let id: String
        let reason: String
        let score: Double
    }

    struct AlertCandidate: Codable, Identifiable {
        let id: String
        let kind: String
        let title: String
        let body: String
        let deadline: String
        let url: String
        let article_id: String
    }

    let engine: String
    let models: [String]?
    let profile_label: String?
    let updated_at: String?
    let day: String
    let headline: String
    let hidden_irrelevant_ddls: Int?
    let stats: Stats
    let suggested_queries: [String]
    let briefing: Briefing
    let deadlines: [DeadlineItem]
    let clusters: [EventCluster]
    let home_ranking: [HomeRank]?
    let alerts: [AlertCandidate]?
    let ms: Int?
}

typealias CampusIntelSnapshot = CampusIntelFeed

struct CampusAskReply: Decodable {
    struct Hit: Decodable, Identifiable {
        let id: String
        let title: String
        let account: String
        let date: String
        let url: String
        let summary: String
        let tags: [String]
        let deadline: String
        let days_left: Int?
        let audience_label: String?
        let reason: String?
        let cluster_id: String
        let match_score: Double
    }

    let query: String
    let model: String?
    let answer: String
    let filtered_irrelevant: Int?
    let hits: [Hit]
    let deadlines: [Hit]
    let cluster: CampusIntelFeed.EventCluster?
    let ms: Int
}

// MARK: - Campus Intelligence Store (Real-Time Personalized BGE + Qwen2.5 Feed & Q&A)

@MainActor final class CampusIntelStore: ObservableObject {
    @Published private(set) var snapshot: CampusIntelFeed?
    @Published private(set) var homeRankOrder: [String: Int] = [:]
    @Published private(set) var homeRankReason: [String: String] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var isAsking = false
    @Published private(set) var reply: CampusAskReply?
    @Published private(set) var errorMessage: String?
    @Published var showAllDDLs = false

    private let cacheURL = URL.applicationSupportDirectory.appendingPathComponent("byra-intel-v2-cache.json")
    private var lastFetch = Date.distantPast
    private var lastProfileKey = ""
    private var askTask: Task<Void, Never>?

    init() {
        if let bytes = try? Data(contentsOf: cacheURL),
           let cached = try? JSONDecoder().decode(CampusIntelFeed.self, from: bytes) {
            applySnapshot(cached)
        }
    }

    private func applySnapshot(_ decoded: CampusIntelFeed) {
        snapshot = decoded
        var order: [String: Int] = [:]
        var reasons: [String: String] = [:]
        if let ranks = decoded.home_ranking {
            for (idx, item) in ranks.enumerated() {
                order[item.id] = idx
                if !item.reason.isEmpty {
                    reasons[item.id] = item.reason
                }
            }
        }
        homeRankOrder = order
        homeRankReason = reasons
    }

    func load(
        grade: String = "",
        college: String = "",
        major: String = "",
        follows: [String] = [],
        showAll: Bool? = nil,
        force: Bool = false
    ) async {
        let allFlag = showAll ?? showAllDDLs
        if let showAll { showAllDDLs = showAll }
        let key = "\(grade)|\(college)|\(major)|\(follows.sorted().joined(separator: ","))|\(allFlag)"
        if !force, snapshot != nil, key == lastProfileKey, Date().timeIntervalSince(lastFetch) < 120 { return }
        guard !isLoading || key != lastProfileKey else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            var comps = URLComponents(string: "https://\(UsageSettings.embeddedHost)/v1/intel/feed")!
            var q: [URLQueryItem] = []
            if !grade.isEmpty { q.append(.init(name: "grade", value: grade)) }
            if !college.isEmpty { q.append(.init(name: "college", value: college)) }
            if !major.isEmpty { q.append(.init(name: "major", value: major)) }
            if !follows.isEmpty { q.append(.init(name: "follows", value: follows.prefix(30).joined(separator: ","))) }
            if allFlag { q.append(.init(name: "all_ddls", value: "1")) }
            comps.queryItems = q.isEmpty ? nil : q
            let url = comps.url ?? URL(string: ByraRelease.mirrorBase + "/api/intel.json")!
            let res = try await PublicHTTP.get(url, limit: 2_000_000, timeout: 8)
            let decoded = try JSONDecoder().decode(CampusIntelFeed.self, from: res.data)
            applySnapshot(decoded)
            lastFetch = .now
            lastProfileKey = key
            errorMessage = nil
            try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? res.data.write(to: cacheURL, options: .atomic)
        } catch {
            // Graceful fallback to static snapshot if neural API is briefly restarting
            do {
                let fallbackURL = URL(string: ByraRelease.mirrorBase + "/api/intel.json")!
                let res = try await PublicHTTP.get(fallbackURL, limit: 2_000_000, timeout: 8)
                let decoded = try JSONDecoder().decode(CampusIntelFeed.self, from: res.data)
                applySnapshot(decoded)
                lastFetch = .now
                errorMessage = nil
            } catch {
                if snapshot == nil { errorMessage = syncReason(error) }
            }
        }
    }

    func ask(_ query: String, grade: String = "", college: String = "", major: String = "") {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { clearReply(); return }
        askTask?.cancel()
        isAsking = true
        errorMessage = nil
        askTask = Task {
            defer { if !Task.isCancelled { isAsking = false } }
            do {
                var comps = URLComponents(string: "https://\(UsageSettings.embeddedHost)/v1/intel/ask")!
                var items = [URLQueryItem(name: "q", value: trimmed)]
                if !grade.isEmpty { items.append(.init(name: "grade", value: grade)) }
                if !college.isEmpty { items.append(.init(name: "college", value: college)) }
                if !major.isEmpty { items.append(.init(name: "major", value: major)) }
                comps.queryItems = items
                guard let url = comps.url else { return }
                let res = try await PublicHTTP.get(url, limit: 512_000, timeout: 8)
                try Task.checkCancellation()
                reply = try JSONDecoder().decode(CampusAskReply.self, from: res.data)
            } catch {
                if !Task.isCancelled { errorMessage = syncReason(error) }
            }
        }
    }

    func clearReply() {
        askTask?.cancel()
        isAsking = false
        reply = nil
        errorMessage = nil
    }
}

// MARK: - Main Byra Campus Intelligence Sheet ("邮苑智脑")

struct ByraAgentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var intel: CampusIntelStore
    @EnvironmentObject private var feed: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var tasks: TaskStore
    @EnvironmentObject private var alerts: CampusNotificationEngine

    let initialTab: Int
    let initialQuery: String?

    @State private var activeTab: Int
    @State private var queryText = ""
    @State private var expandedClusters: Set<String> = []
    @State private var openedEntry: FeedEntry?
    @State private var showProfilePicker = false
    @State private var showAlertSettings = false
    @FocusState private var searchFocused: Bool

    init(initialTab: Int = 0, initialQuery: String? = nil) {
        self.initialTab = initialTab
        self.initialQuery = initialQuery
        _activeTab = State(initialValue: initialTab)
    }

    private var collegeShort: String {
        prefs.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
    }

    private var profileBadgeText: String {
        let parts = [profile.grade, collegeShort, profile.major].filter { !$0.isEmpty }
        return parts.isEmpty ? "设置年级与专业" : parts.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    profilePillBar
                    askBar
                    promptChips

                    if let err = intel.errorMessage {
                        Label(err, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .glassCard(12)
                    }

                    if intel.isAsking {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("检索中…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(16)
                    } else if let reply = intel.reply {
                        askResultSection(reply)
                    } else {
                        segmentBar
                        if let snap = intel.snapshot {
                            if activeTab == 0 {
                                briefingTab(snap)
                            } else if activeTab == 1 {
                                deadlinesTab(snap)
                            } else {
                                clustersTab(snap)
                            }
                        } else if intel.isLoading {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 40)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("邮苑智脑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAlertSettings = true } label: {
                        Image(systemName: alerts.enabled ? "bell.badge.fill" : "bell")
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .accessibilityLabel("智脑弹窗提醒")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.fontWeight(.semibold)
                }
            }
            .navigationDestination(isPresented: Binding(get: { openedEntry != nil }, set: { if !$0 { openedEntry = nil } })) {
                if let entry = openedEntry {
                    FeedDetailView(entry: entry)
                }
            }
            .sheet(isPresented: $showProfilePicker) {
                QuickAcademicProfileSheet {
                    Task { await reloadPersonalized(force: true) }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showAlertSettings) {
                SmartAlertSettingsSheet(profileLabel: profileBadgeText, topDDL: intel.snapshot?.deadlines.first)
                    .presentationDetents([.medium])
            }
            .task {
                await reloadPersonalized(force: false)
                if let first = intel.snapshot?.clusters.first {
                    expandedClusters.insert(first.id)
                }
                if let q = initialQuery, !q.isEmpty {
                    queryText = q
                    intel.ask(q, grade: profile.grade, college: collegeShort, major: profile.major)
                }
            }
            .refreshable {
                await reloadPersonalized(force: true)
            }
        }
        .tint(CampusPalette.ink(scheme))
    }

    private func reloadPersonalized(force: Bool) async {
        await intel.load(
            grade: profile.grade,
            college: collegeShort,
            major: profile.major,
            follows: Array(prefs.followedAccounts),
            showAll: intel.showAllDDLs,
            force: force
        )
        if let snap = intel.snapshot {
            alerts.syncIntelAlerts(deadlines: snap.deadlines, alerts: snap.alerts ?? [])
        }
    }

    // MARK: - Interactive Student Profile Pill

    private var profilePillBar: some View {
        Button { showProfilePicker = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CampusPalette.pillInk(scheme))
                    .frame(width: 24, height: 24)
                    .background(CampusPalette.pillFill(scheme), in: Circle())
                Text(profileBadgeText)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background { CampusSurface(radius: 16) }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Top Ask Bar + Live Suggested Chips

    private var askBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField("问北邮…", text: $queryText)
                .focused($searchFocused)
                .font(.system(size: 15))
                .submitLabel(.search)
                .onSubmit { triggerAsk() }

            if !queryText.isEmpty || intel.reply != nil {
                Button {
                    queryText = ""
                    intel.clearReply()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button { triggerAsk() } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CampusPalette.pillInk(scheme))
                    .frame(width: 30, height: 30)
                    .background(CampusPalette.pillFill(scheme), in: Circle())
                    .opacity(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.32 : 1)
            }
            .buttonStyle(.plain)
            .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background { CampusSurface(radius: 22, raised: true) }
    }

    private var promptChips: some View {
        let chips = intel.snapshot?.suggested_queries ?? ["近期截止事项", "元旦寒假安排", "可加创新学分", "两校区班车"]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(chips, id: \.self) { chip in
                    let active = intel.reply?.query == chip
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        queryText = chip
                        searchFocused = false
                        intel.ask(chip, grade: profile.grade, college: collegeShort, major: profile.major)
                    } label: {
                        Text(chip)
                            .font(.system(size: 12.5, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme).opacity(0.84))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(active ? CampusPalette.pillFill(scheme) : CampusPalette.tonal(scheme).opacity(0.85), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var segmentBar: some View {
        let labels = [
            "精粹",
            "DDL \(intel.snapshot?.deadlines.count ?? 0)",
            "脉络 \(intel.snapshot?.clusters.count ?? 0)"
        ]
        return HStack(spacing: 4) {
            ForEach(labels.indices, id: \.self) { idx in
                let active = activeTab == idx
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy) { activeTab = idx }
                } label: {
                    Text(labels[idx])
                        .font(.system(size: 13, weight: active ? .bold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(active ? CampusPalette.pillInk(scheme) : CampusPalette.muted(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(active ? CampusPalette.pillFill(scheme) : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(CampusPalette.tonal(scheme).opacity(0.82), in: Capsule())
    }

    // MARK: - Module 2: Neural Hybrid Q&A Synthesis & Grounded Citations

    private func askResultSection(_ reply: CampusAskReply) -> some View {
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 11, weight: .bold))
                    Text("智脑").font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(ink.opacity(0.65))
                Text(reply.answer)
                    .font(.system(size: 15.5, weight: .semibold))
                    .lineSpacing(4)
                    .foregroundStyle(ink)
            }
            .obsidian(17)

            if !reply.deadlines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("关联截止事项")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                    ForEach(reply.deadlines.prefix(3)) { item in
                        deadlineCard(
                            title: item.title,
                            account: item.account,
                            deadline: item.deadline,
                            daysLeft: item.days_left ?? 0,
                            credit: "",
                            reason: item.reason ?? item.audience_label ?? "",
                            alertCopy: nil,
                            url: item.url,
                            articleID: item.id
                        )
                    }
                }
            }

            if let cluster = reply.cluster {
                VStack(alignment: .leading, spacing: 8) {
                    Text("关联事件脉络")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                    clusterCard(cluster, forceExpanded: true)
                }
            }

            if !reply.hits.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    Text("原文溯源 · \(reply.hits.count) 条")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                    ForEach(reply.hits) { hit in
                        Button { openArticle(id: hit.id, urlString: hit.url) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(hit.account)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .padding(.horizontal, 8).padding(.vertical, 2.5)
                                        .background(CampusPalette.tonal(scheme), in: Capsule())
                                    if !hit.deadline.isEmpty {
                                        Text("截止 \(String(hit.deadline.suffix(5)))")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(CampusPalette.pillInk(scheme))
                                            .padding(.horizontal, 7).padding(.vertical, 2.5)
                                            .background(CampusPalette.pillFill(scheme), in: Capsule())
                                    } else if let lbl = hit.audience_label, !lbl.isEmpty, lbl != "全校师生" {
                                        Text(lbl)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(String(hit.date.suffix(5)).replacingOccurrences(of: "-", with: "."))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Text(hit.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                if !hit.summary.isEmpty {
                                    Text(hit.summary)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Module 3: Dual-Model Personalized Briefing

    private func briefingTab(_ snap: CampusIntelFeed) -> some View {
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text(snap.headline)
                    .font(.system(size: 17.5, weight: .bold))
                    .foregroundStyle(ink)
                HStack(spacing: 0) {
                    pulseStat("\(snap.stats.deadline_count)", "相关截止")
                    ink.opacity(0.15).frame(width: 0.5, height: 24)
                    pulseStat("\(snap.hidden_irrelevant_ddls ?? 0)", "已过滤")
                    ink.opacity(0.15).frame(width: 0.5, height: 24)
                    pulseStat("\(snap.stats.cluster_count)", "热点脉络")
                }
            }
            .obsidian(17)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(snap.briefing.top_picks.prefix(8)) { item in
                    briefRow(item)
                }
            }
        }
    }

    private func pulseStat(_ value: String, _ label: String) -> some View {
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .monospaced)).foregroundStyle(ink)
            Text(label).font(.system(size: 11)).foregroundStyle(ink.opacity(0.56))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private func briefRow(_ item: CampusIntelFeed.BriefItem) -> some View {
        Button { openArticle(id: item.id, urlString: item.url) } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(item.account)
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 8).padding(.vertical, 2.5)
                        .background(CampusPalette.tonal(scheme), in: Capsule())
                    if let reason = item.reason, !reason.isEmpty, reason != "全校师生" {
                        Text("✦ \(reason)")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(CampusPalette.pillInk(scheme))
                            .padding(.horizontal, 7).padding(.vertical, 2.5)
                            .background(CampusPalette.pillFill(scheme), in: Capsule())
                    }
                    if !item.deadline.isEmpty, let left = item.days_left {
                        Text(left == 0 ? "今天截止" : "\(left) 天后")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(item.date.suffix(5)).replacingOccurrences(of: "-", with: "."))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(item.title)
                    .font(.system(size: 15.5, weight: .bold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                if !item.summary.isEmpty {
                    Text(item.summary)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Module 1: Audience-Filtered DDL Radar (Hides Irrelevant DDLs Automatically)

    private func deadlinesTab(_ snap: CampusIntelFeed) -> some View {
        let hidden = snap.hidden_irrelevant_ddls ?? 0
        return VStack(alignment: .leading, spacing: 11) {
            if hidden > 0 || intel.showAllDDLs {
                HStack(spacing: 8) {
                    Image(systemName: intel.showAllDDLs ? "eye" : "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text(intel.showAllDDLs ? "全部截止" : "已过滤 \(hidden) 项无关")
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        intel.showAllDDLs.toggle()
                        Task { await reloadPersonalized(force: true) }
                    } label: {
                        Text(intel.showAllDDLs ? "仅相关" : "全部")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(CampusPalette.pillInk(scheme))
                            .padding(.horizontal, 10).padding(.vertical, 4.5)
                            .background(CampusPalette.pillFill(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background { CampusSurface(radius: 15) }
            }

            if snap.deadlines.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal").font(.title2).foregroundStyle(.secondary)
                    Text("暂无与你相关的紧迫截止").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .glassCard(24)
            } else {
                ForEach(snap.deadlines) { item in
                    deadlineCard(
                        title: item.title,
                        account: item.account,
                        deadline: item.deadline,
                        daysLeft: item.days_left,
                        credit: item.credit,
                        reason: item.reason ?? item.audience_label ?? "",
                        alertCopy: item.alert_copy,
                        url: item.url,
                        articleID: item.id
                    )
                }
            }
        }
    }

    private func deadlineCard(
        title: String, account: String, deadline: String, daysLeft: Int,
        credit: String, reason: String, alertCopy: String?, url: String, articleID: String
    ) -> some View {
        let added = tasks.tasks.contains { $0.title == title && $0.sourceKind == .feed }
        let urgent = daysLeft <= 3
        return HStack(alignment: .center, spacing: 13) {
            VStack(spacing: 2) {
                Text(daysLeft == 0 ? "今天" : "\(daysLeft)")
                    .font(.system(size: daysLeft == 0 ? 18 : 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(daysLeft == 0 ? "截止" : "天后")
                    .font(.system(size: 10.5, weight: .semibold))
                    .opacity(0.68)
            }
            .foregroundStyle(urgent ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme))
            .frame(width: 56, height: 58)
            .background(
                urgent ? CampusPalette.pillFill(scheme) : CampusPalette.tonal(scheme),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(account)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("·").foregroundStyle(.secondary)
                    Text(String(deadline.suffix(5)).replacingOccurrences(of: "-", with: "."))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    if !credit.isEmpty {
                        Text(credit)
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6).padding(.vertical, 1.5)
                            .background(CampusPalette.tonal(scheme), in: Capsule())
                    } else if !reason.isEmpty {
                        Text(reason)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 1.5)
                            .background(CampusPalette.tonal(scheme), in: Capsule())
                    }
                }
                Text(title)
                    .font(.system(size: 14.5, weight: .bold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 8) {
                    Button {
                        addDeadlineTask(title: title, account: account, deadline: deadline, url: url)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: added ? "checkmark" : "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(added ? "已加待办" : "加待办")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(added ? CampusPalette.muted(scheme) : CampusPalette.pillInk(scheme))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(added ? CampusPalette.tonal(scheme) : CampusPalette.pillFill(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(added)

                    Button {
                        openArticle(id: articleID, urlString: url)
                    } label: {
                        Text("看原文 ›")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .glassCard(14)
    }

    // MARK: - Module 4: Auto-Clustered Campus Storylines & Timelines

    private func clustersTab(_ snap: CampusIntelFeed) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(snap.clusters) { cl in
                clusterCard(cl, forceExpanded: false)
            }
        }
    }

    private func clusterCard(_ cl: CampusIntelFeed.EventCluster, forceExpanded: Bool) -> some View {
        let isOpen = forceExpanded || expandedClusters.contains(cl.id)
        return VStack(alignment: .leading, spacing: 11) {
            Button {
                guard !forceExpanded else { return }
                withAnimation(.snappy) {
                    if expandedClusters.contains(cl.id) { expandedClusters.remove(cl.id) }
                    else { expandedClusters.insert(cl.id) }
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("\(cl.count) 篇动态")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(CampusPalette.pillInk(scheme))
                                .padding(.horizontal, 8).padding(.vertical, 2.5)
                                .background(CampusPalette.pillFill(scheme), in: Capsule())
                            if cl.account_count > 1 {
                                Text("\(cl.account_count) 部门联动")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Text(String(cl.latest_date.suffix(5)).replacingOccurrences(of: "-", with: "."))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(cl.topic)
                            .font(.system(size: 16, weight: .bold))
                            .multilineTextAlignment(.leading)
                    }
                    if !forceExpanded {
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(cl.timeline.prefix(5).enumerated()), id: \.element.id) { idx, node in
                        Button { openArticle(id: node.id, urlString: node.url) } label: {
                            HStack(alignment: .top, spacing: 11) {
                                VStack(spacing: 0) {
                                    Circle()
                                        .fill(idx == 0 ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme).opacity(0.5))
                                        .frame(width: 7, height: 7)
                                        .padding(.top, 5)
                                    if idx < min(5, cl.timeline.count) - 1 {
                                        Rectangle()
                                            .fill(CampusPalette.muted(scheme).opacity(0.25))
                                            .frame(width: 1)
                                            .frame(maxHeight: .infinity)
                                    }
                                }
                                .frame(width: 10)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(String(node.date.suffix(5)).replacingOccurrences(of: "-", with: "."))
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                        Text(node.account)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Text(node.title)
                                        .font(.system(size: 13.5, weight: idx == 0 ? .semibold : .medium))
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                }
                                .padding(.bottom, idx < min(5, cl.timeline.count) - 1 ? 11 : 2)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .glassCard(15)
    }

    // MARK: - Helpers

    private func triggerAsk() {
        searchFocused = false
        intel.ask(queryText, grade: profile.grade, college: collegeShort, major: profile.major)
    }

    private func addDeadlineTask(title: String, account: String, deadline: String, url: String) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let due = CampusTime.parse(deadline)
        tasks.save(CampusTask(
            title: title,
            dueDate: due,
            note: "\(account) · 截止 \(deadline)",
            sourceKind: .feed,
            sourceLabel: account,
            sourceURL: url
        ))
    }

    private func openArticle(id: String, urlString: String) {
        if let match = feed.entries.first(where: { $0.id == id || $0.url?.absoluteString == urlString }) {
            openedEntry = match
        } else if let link = secureLink(urlString) {
            openURL(link)
        }
    }
}

// MARK: - Inline Quick Academic Profile Switcher (Grade + College + Major)

private struct QuickAcademicProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @State private var customMajor = ""
    let onApply: () -> Void

    private var colleges: [Channel] { ChannelCatalog.all.filter { $0.group == .college } }
    private var selectedCollege: Channel { ChannelCatalog.channel(prefs.primaryCollege ?? "北邮信息与通信工程学院") }
    private var majors: [String] { UserProfileStore.suggestedMajors(for: selectedCollege.shortName) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("年级阶段").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(UserProfileStore.grades, id: \.self) { g in
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        profile.grade = profile.grade == g ? "" : g
                                    } label: {
                                        CampusChip(text: g, active: profile.grade == g)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("所在学院").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(colleges) { col in
                                    let active = selectedCollege.id == col.id
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        prefs.setPrimaryCollege(col)
                                        let nextMajors = UserProfileStore.suggestedMajors(for: col.shortName)
                                        if !nextMajors.contains(profile.major) {
                                            profile.major = nextMajors.first ?? ""
                                            customMajor = profile.major
                                        }
                                    } label: {
                                        CampusChip(text: col.shortName, active: active)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("专业方向").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(majors, id: \.self) { m in
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        profile.major = m
                                        customMajor = m
                                    } label: {
                                        CampusChip(text: m, active: profile.major == m)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        TextField("自定义专业", text: $customMajor)
                            .font(.system(size: 14.5))
                            .padding(12)
                            .glassCard(0)
                    }

                    Button {
                        let cleaned = String(customMajor.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
                        if !cleaned.isEmpty { profile.major = cleaned }
                        onApply()
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(CampusPalette.pillInk(scheme))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(CampusPalette.pillFill(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("身份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
            .onAppear { customMajor = profile.major }
        }
        .tint(CampusPalette.ink(scheme))
    }
}

// MARK: - Opt-In Smart Alert Settings Sheet

private struct SmartAlertSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var alerts: CampusNotificationEngine
    let profileLabel: String
    let topDDL: CampusIntelFeed.DeadlineItem?
    @State private var deniedHint = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 11) {
                    Toggle("智脑提醒", isOn: Binding(
                        get: { alerts.enabled },
                        set: { wantOn in
                            Task {
                                let ok = await alerts.setOptIn(wantOn)
                                deniedHint = wantOn && !ok
                            }
                        }
                    ))
                    .font(.system(size: 16, weight: .bold))
                    .tint(CampusPalette.ink(scheme))

                    if deniedHint || alerts.authorization == .denied {
                        Text("请在系统设置中开启通知")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .glassCard(16)

                VStack(spacing: 9) {
                    ForEach([
                        ("clock.badge.exclamationmark", "专属 DDL 准时叫醒", "自动筛除无关院系，只提醒你的紧迫截止"),
                        ("sparkles", "本院与关注动态速达", "奖学金、竞赛报名与教务通知第一时间推送"),
                        ("megaphone", "新版本与速报直达", "重要功能升级与校园服务公告不错过")
                    ], id: \.1) { icon, title, detail in
                        HStack(spacing: 11) {
                            Image(systemName: icon)
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 32, height: 32)
                                .background(CampusPalette.tonal(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title).font(.system(size: 13.5, weight: .bold))
                                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .glassCard(12)
                    }
                }

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    alerts.sendPreviewAlert(profileLabel: profileLabel, topDDL: topDDL)
                    dismiss()
                } label: {
                    Text("试发一条提醒")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding(16)
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.fontWeight(.semibold) }
            }
            .task { await alerts.refreshAuthorization() }
        }
        .tint(CampusPalette.ink(scheme))
    }
}
