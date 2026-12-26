import Foundation
import Combine
import Network

struct FeedSource: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var url: URL
    static let builtin = FeedSource(id: UUID(uuidString:"99BC1C7C-7273-4E97-AD41-58663A4AB72C")!,
                                    name: "北邮官网直连（10 栏目）", url: OfficialPage.all[0].url)
    static let beijingMirror = FeedSource(id: UUID(uuidString:"5B1E2A7F-8D4C-4F1E-9A2B-479425014001")!,
                                          name: "北京全校极速聚合", url: URL(string: "https://47.94.250.140/byra/api/articles.json")!)
    // Preserve the 2.3 cache key.
    static let legacy = FeedSource(id: UUID(uuidString:"79CB9BF0-5CB7-4C25-879E-F5F2205C25DA")!,
                                  name: "全校公众号频道源", url: URL(string:"https://bupt-board.pages.dev/articles.json")!)
    var isDefault: Bool { id == Self.builtin.id }
    var isBeijing: Bool { id == Self.beijingMirror.id }
    var isBuiltin: Bool { id == Self.builtin.id || id == Self.beijingMirror.id }
}

struct FeedEndpoint: Identifiable {
    let id: String
    let name: String
    let url: URL
    let page: OfficialPage?
    var isLegacy: Bool { id == FeedSource.legacy.id.uuidString }

    init(_ page: OfficialPage) {
        self.page = page
        id = page.id
        name = page.title
        url = page.url
    }
    init(_ source: FeedSource) {
        page = nil
        id = source.id.uuidString
        name = source.name
        url = source.url
    }

    func file(_ directory: URL) -> URL { directory.appendingPathComponent("feed-\(id).plist") }

    func cached(in directory: URL) -> FeedPart? {
        if let data = try? Data(contentsOf: file(directory)),
           let cache = try? PropertyListDecoder().decode(FeedCache.self, from: data),
           cache.url == url, let part = try? FeedPart(cache) { return part }
        if isLegacy {
            for folder in [directory, .cachesDirectory] {
                if let bytes = try? Data(contentsOf: folder.appendingPathComponent("campus-public-feed.json")),
                   let part = try? FeedPart(FeedCache(url: url, data: bytes, etag: nil, synced: (try? folder.appendingPathComponent("campus-public-feed.json").resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)) {
                    return part
                }
            }
        }
        return nil
    }

    func fetch(previous: FeedPart?, loader: FeedLoader) async throws -> FeedPart {
        let response = try await loader(self, previous?.cache.etag)
        try Task.checkCancellation()
        if response.code == 304, var part = previous, part.cache.etag != nil {
            part.cache.synced = Date()
            return part
        }
        guard response.code == 200 else { throw PublicFailure.status(response.code) }
        let data: Data
        if let page {
            var articles = try page.parse(response.data)
            if let previous, let history = try? JSONDecoder().decode([OfficialPage.Story].self, from: previous.cache.data) {
                let current = Set(articles.map(\.id))
                articles += history.filter { !current.contains($0.id) }.prefix(max(0, 100 - articles.count))
            }
            data = try JSONEncoder().encode(articles)
        } else {
            data = response.data
        }
        return try FeedPart(FeedCache(url: url, data: data, etag: response.etag, synced: Date()))
    }

    static let live: FeedLoader = { endpoint, etag in
        if endpoint.page != nil {
            return try await PublicHTTP.get(endpoint.url, etag: etag, limit: 1_500_000,
                                            timeout: 8, accept: "text/html")
        }
        return try await PublicHTTP.get(endpoint.url, etag: etag)
    }
}

typealias FeedLoader = @Sendable (FeedEndpoint, String?) async throws -> PublicReply

struct FeedCache: Codable {
    let url: URL
    let data: Data
    let etag: String?
    var synced: Date
}

struct FeedPart {
    var cache: FeedCache
    let entries: [FeedEntry]
    let names: Set<String>
    init(_ cache: FeedCache) throws {
        self.cache = cache
        let payload = try JSONDecoder().decode(FeedPayload.self, from: cache.data)
        entries = payload.entries()
        guard !entries.isEmpty else { throw PublicFailure.unreadable }
        names = Set(payload.sources.map(\.name))
    }
}

private struct FeedSnapshot {
    let entries: [FeedEntry]
    let grouped: [String: [FeedEntry]]
    let channels: [Channel]
    let signature: [String]
    init(_ parts: [FeedPart]) {
        var seen = Set<String>()
        entries = parts.flatMap(\.entries).filter { seen.insert($0.id).inserted }.sorted {
            if $0.date == $1.date { return $0.id < $1.id }
            return ($0.date ?? .distantPast) > ($1.date ?? .distantPast)
        }
        grouped = Dictionary(grouping: entries, by: \.source)
        let extras = Set(grouped.keys).union(parts.flatMap(\.names)).subtracting(ChannelCatalog.byName.keys)
        channels = ChannelCatalog.all + extras.sorted().map(ChannelCatalog.channel)
        signature = entries.map { "\($0.id)|\($0.title)|\($0.stamp)" }
    }
}

@MainActor final class FeedStore: ObservableObject {
    @Published private(set) var sources: [FeedSource]
    @Published private(set) var selected: FeedSource
    @Published private(set) var supplement: Bool
    @Published private(set) var message: String?
    @Published private(set) var isLoading = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var revision = 0
    @Published private(set) var diagnostics = [String: String]()
    @Published private var snapshot: FeedSnapshot?
    var entries: [FeedEntry] { snapshot?.entries ?? [] }
    var activeChannelCount: Int { snapshot?.grouped.count ?? 0 }
    var channels: [Channel] { snapshot?.channels ?? ChannelCatalog.all }
    func entries(for channel: Channel) -> [FeedEntry] { snapshot?.grouped[channel.id] ?? [] }
    private var pathMonitor: NWPathMonitor?
    private var wasOffline = false
    private var recoveredWhileLoading = false
    private var currentRefresh: Task<Void, Never>?
    private var generation = 0
    private var lastAttempt: Date?
    private var parts = [String: FeedPart]()
    private let directory: URL
    private let defaults: UserDefaults
    private let loader: FeedLoader

    var endpoints: [FeedEndpoint] {
        if !selected.isDefault { return [FeedEndpoint(selected)] }
        return OfficialPage.all.map(FeedEndpoint.init) + (supplement ? [FeedEndpoint(.legacy)] : [])
    }

    init(defaults: UserDefaults = .standard, directory: URL = .applicationSupportDirectory,
         loader: @escaping FeedLoader = FeedEndpoint.live, defaultToBeijing: Bool = true) {
        self.defaults = defaults
        self.directory = directory
        self.loader = loader
        let saved = (try? JSONDecoder().decode([FeedSource].self, from: defaults.data(forKey:"feedSources") ?? Data())) ?? []
        var ids: Set<UUID> = [FeedSource.builtin.id, FeedSource.beijingMirror.id, FeedSource.legacy.id]
        let custom = saved.filter { ids.insert($0.id).inserted && secureLink($0.url.absoluteString) == $0.url }
        let allSources: [FeedSource] = [.beijingMirror, .builtin] + custom
        sources = allSources

        // Smoothly migrate untouched installs to the full-college Beijing node so every college has live news.
        let migratedKey = "feedMigratedBeijingFullV26"
        var storedID = defaults.string(forKey: "selectedFeed")
        if defaultToBeijing && !defaults.bool(forKey: migratedKey) {
            defaults.set(true, forKey: migratedKey)
            if storedID == nil || storedID == FeedSource.builtin.id.uuidString {
                storedID = FeedSource.beijingMirror.id.uuidString
                defaults.set(storedID, forKey: "selectedFeed")
            }
        }
        let fallbackDefault: FeedSource = defaultToBeijing ? .beijingMirror : .builtin
        selected = allSources.first { $0.id.uuidString == storedID } ?? fallbackDefault

        if defaults.object(forKey: "includeWechatFeed") == nil {
            supplement = true
        } else {
            supplement = defaults.bool(forKey: "includeWechatFeed")
        }

        // Pre-hydrate cached entries synchronously on init so the very first rendered frame has zero blank flash.
        let targets = endpoints
        let cached = targets.compactMap { target in target.cached(in: directory).map { (target.id, $0) } }
        if !cached.isEmpty {
            parts = Dictionary(uniqueKeysWithValues: cached)
            let ordered = targets.compactMap { parts[$0.id] }
            snapshot = FeedSnapshot(ordered)
            lastSync = ordered.map(\.cache.synced).max()
            if let synced = lastSync, Date().timeIntervalSince(synced) < 600 {
                lastAttempt = synced
            }
        }
    }

    func save(_ source: FeedSource) async {
        guard !source.isBuiltin, source.id != FeedSource.legacy.id, secureLink(source.url.absoluteString) == source.url else { return }
        if let i = sources.firstIndex(where: { $0.id == source.id }) {
            if sources[i].url != source.url { try? FileManager.default.removeItem(at: FeedEndpoint(source).file(directory)) }
            sources[i] = source
        } else { sources.append(source) }
        persist()
        await select(source)
    }

    func delete(_ source: FeedSource) async {
        guard !source.isBuiltin else { return }
        sources.removeAll { $0.id == source.id }
        try? FileManager.default.removeItem(at: FeedEndpoint(source).file(directory))
        persist()
        if selected.id == source.id { await select(.builtin) }
    }

    func includeSupplement(_ value: Bool) async {
        supplement = value
        defaults.set(value, forKey: "includeWechatFeed")
        if selected.isDefault { await select(.builtin) }
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(sources.filter { !$0.isBuiltin }),forKey:"feedSources")
    }

    func select(_ source: FeedSource) async {
        selected = source
        defaults.set(source.id.uuidString,forKey:"selectedFeed")
        parts.removeAll()
        diagnostics.removeAll()
        snapshot = nil
        lastSync = nil
        revision += 1
        await refresh()
    }

    deinit { pathMonitor?.cancel() }

    private func observeConnectivity() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                let recovered = wasOffline && online
                wasOffline = !online
                if recovered {
                    if isLoading { recoveredWhileLoading = true }
                    else if message != nil { await refresh() }
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "Byra.Connectivity"))
        pathMonitor = monitor
    }

    func load() async {
        observeConnectivity()
        guard !isLoading, Date().timeIntervalSince(lastAttempt ?? .distantPast) > (message == nil ? 900 : 60) else { return }
        await refresh()
    }

    private func publish() {
        let ordered = endpoints.compactMap { parts[$0.id] }
        let next = FeedSnapshot(ordered)
        lastSync = ordered.map(\.cache.synced).max()
        if snapshot?.signature != next.signature || snapshot?.channels.count != next.channels.count {
            snapshot = next
            revision += 1
        }
    }

    func refresh() async {
        currentRefresh?.cancel()
        generation += 1
        let ticket = generation
        let work = Task { await self.refreshEndpoints(ticket) }
        currentRefresh = work
        await withTaskCancellationHandler {
            await work.value
        } onCancel: {
            work.cancel()
        }
        if ticket == generation { currentRefresh = nil }
    }

    private func refreshEndpoints(_ ticket: Int) async {
        guard ticket == generation else { return }
        isLoading = true
        lastAttempt = Date()
        message = nil
        defer {
            if generation == ticket {
                isLoading = false
                if Task.isCancelled { lastAttempt = nil }
                let shouldRetry = recoveredWhileLoading && message != nil && !Task.isCancelled
                recoveredWhileLoading = false
                if shouldRetry {
                    Task { [weak self] in
                        guard let self, self.generation == ticket else { return }
                        await self.refresh()
                    }
                }
            }
        }
        let targets = endpoints, folder = directory, load = loader
        if parts.isEmpty {
            let cached = await Task.detached(priority: .userInitiated) {
                targets.compactMap { target in target.cached(in: folder).map { (target.id, $0) } }
            }.value
            guard ticket == generation, !Task.isCancelled else { return }
            parts = Dictionary(uniqueKeysWithValues: cached)
            if !parts.isEmpty { publish() }
        }
        var nextDiagnostics = [String: String]()
        var errors = [String: String]()
        var pendingCacheWrites = [(FeedEndpoint, FeedCache)]()
        await withTaskGroup(of: (FeedEndpoint, Result<FeedPart, Error>).self) { group in
            for target in targets {
                let old = parts[target.id]
                group.addTask {
                    do { return (target, .success(try await target.fetch(previous: old, loader: load))) }
                    catch { return (target, .failure(error)) }
                }
            }
            for await (target, result) in group {
                guard ticket == generation, !Task.isCancelled else { group.cancelAll(); return }
                switch result {
                case .success(let part):
                    parts[target.id] = part
                    var status = "\(part.entries.count) 条"
                    if let newest = part.entries.first?.date {
                        status += " · 最新 " + CampusTime.format(newest, "yyyy.MM.dd")
                    }
                    nextDiagnostics[target.id] = status
                    pendingCacheWrites.append((target, part.cache))
                case .failure(let error):
                    let reason = syncReason(error)
                    errors[target.id] = reason
                    let stale = parts[target.id].map {
                        $0.cache.synced == .distantPast ? " · 已缓存" : " · 缓存 " + CampusTime.format($0.cache.synced, "MM.dd HH:mm")
                    }
                    nextDiagnostics[target.id] = reason + (stale ?? " · 无缓存")
                }
            }
        }
        guard ticket == generation, !Task.isCancelled else { return }

        if !pendingCacheWrites.isEmpty {
            let writes = pendingCacheWrites
            let failedIDs = await Task.detached(priority: .utility) { () -> Set<String> in
                var failed = Set<String>()
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let encoder = PropertyListEncoder()
                for (target, cache) in writes {
                    do {
                        let bytes = try encoder.encode(cache)
                        try bytes.write(to: target.file(folder), options: .atomic)
                    } catch { failed.insert(target.id) }
                }
                return failed
            }.value
            guard ticket == generation, !Task.isCancelled else { return }
            for id in failedIDs { nextDiagnostics[id] = (nextDiagnostics[id] ?? "") + " · 无法写入缓存" }
            publish()
        }
        diagnostics = nextDiagnostics

        guard !errors.isEmpty else { return }
        if errors.count == targets.count {
            let cause = targets.compactMap { errors[$0.id] }.first ?? "同步失败"
            message = cause + (entries.isEmpty ? "，请稍后重试。" : "，已保留离线内容。")
        } else {
            message = "\(targets.count - errors.count)/\(targets.count) 个栏目已更新，点此查看详情。"
        }
    }

    nonisolated static func test(_ url: URL) async -> String {
        let start = Date()
        do {
            let reply = try await PublicHTTP.get(url)
            let payload = try JSONDecoder().decode(FeedPayload.self, from: reply.data)
            return "HTTP \(reply.code) · \(payload.items.count) 条 · \(Int(Date().timeIntervalSince(start)*1000)) ms"
        } catch { return syncReason(error) }
    }
}
