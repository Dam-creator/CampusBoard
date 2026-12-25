import Foundation
import Combine

struct FeedSource: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var url: URL
    static let builtin = FeedSource(id: UUID(uuidString:"79CB9BF0-5CB7-4C25-879E-F5F2205C25DA")!, name:"北邮信息差公开聚合源",url:URL(string:"https://bupt-board.pages.dev/articles.json")!)
    var isDefault: Bool { id == Self.builtin.id }
    var cache: URL { URL.applicationSupportDirectory.appendingPathComponent("feed-\(id).plist") }
}

private struct FeedSnapshot {
    let entries: [FeedEntry]
    let grouped: [String:[FeedEntry]]
    let channels: [Channel]
    let etag: String?
    let synced: Date
    init(data:Data,etag:String?,synced:Date) throws {
        self.etag = etag; self.synced = synced
        let payload = try JSONDecoder().decode(FeedPayload.self,from:data)
        entries = payload.entries()
        grouped = Dictionary(grouping:entries,by:\.source)
        let extras = Set(grouped.keys).union(payload.sources.map(\.name)).subtracting(ChannelCatalog.byName.keys)
        channels = ChannelCatalog.all + extras.sorted().map(ChannelCatalog.channel)
    }
}

private struct FeedCache: Codable {
    let url: URL
    let data: Data
    let etag: String?
    let synced: Date

    static func read(_ source: FeedSource) -> FeedSnapshot? {
        if let bytes = try? Data(contentsOf:source.cache),
           let saved = try? PropertyListDecoder().decode(Self.self,from:bytes), saved.url == source.url,
           let snapshot = try? FeedSnapshot(data:saved.data,etag:saved.etag,synced:saved.synced) { return snapshot }
        guard source.isDefault else { return nil }
        for folder in [URL.applicationSupportDirectory, .cachesDirectory] {
            let file = folder.appendingPathComponent("campus-public-feed.json")
            if let bytes = try? Data(contentsOf:file), let parsed = try? FeedSnapshot(data:bytes,etag:nil,synced:.distantPast) { return parsed }
        }
        return nil
    }
}

@MainActor final class FeedStore: ObservableObject {
    @Published private(set) var sources: [FeedSource]
    @Published private(set) var selected: FeedSource
    @Published private(set) var displayed: FeedSource?
    @Published private(set) var message: String?
    @Published private(set) var isLoading = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var revision = 0
    @Published private var snapshot: FeedSnapshot?
    var entries: [FeedEntry] { snapshot?.entries ?? [] }
    var channels: [Channel] { snapshot?.channels ?? ChannelCatalog.all }
    func entries(for channel: Channel) -> [FeedEntry] { snapshot?.grouped[channel.id] ?? [] }
    private var generation = 0
    private var started = false

    init() {
        let defaults = UserDefaults.standard
        let saved = (try? JSONDecoder().decode([FeedSource].self, from: defaults.data(forKey:"feedSources") ?? Data())) ?? []
        sources = [.builtin] + saved
        selected = saved.first { $0.id.uuidString == defaults.string(forKey:"selectedFeed") } ?? .builtin
    }

    func save(_ source: FeedSource) async {
        guard !source.isDefault else { return }
        if let i = sources.firstIndex(where: { $0.id == source.id }) {
            if sources[i].url != source.url { try? FileManager.default.removeItem(at: source.cache) }
            sources[i] = source
        } else { sources.append(source) }
        persist()
        await select(source)
    }

    func delete(_ source: FeedSource) async {
        guard !source.isDefault else { return }
        sources.removeAll { $0.id == source.id }
        try? FileManager.default.removeItem(at:source.cache)
        persist()
        if selected.id == source.id { await select(.builtin) }
    }

    private func persist() {
        UserDefaults.standard.set(try? JSONEncoder().encode(sources.filter { !$0.isDefault }),forKey:"feedSources")
    }

    func select(_ source: FeedSource) async {
        selected = source
        UserDefaults.standard.set(source.id.uuidString,forKey:"selectedFeed")
        snapshot = nil; displayed = nil; lastSync = nil; revision += 1
        await refresh()
    }

    func load() async {
        if !started { started = true; await refresh() }
    }

    private func publish(_ result: FeedSnapshot, from source: FeedSource) {
        snapshot = result; displayed = source; revision += 1
        let key = "sync.\(source.id)"
        lastSync = max(result.synced, UserDefaults.standard.object(forKey:key) as? Date ?? .distantPast)
    }

    func refresh() async {
        generation += 1
        let ticket = generation
        isLoading = true; message = nil
        defer { if generation == ticket { isLoading = false } }
        // Only fall back to the public endpoint when a custom feed has no usable cache.
        for source in selected.isDefault ? [selected] : [selected, .builtin] {
            if snapshot == nil, let cached = await Task.detached(priority:.userInitiated,operation:{ FeedCache.read(source) }).value {
                guard generation == ticket else { return }
                publish(cached,from:source)
            }
            guard generation == ticket else { return }
            do {
                var request = URLRequest(url:source.url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:18)
                request.setValue("application/json",forHTTPHeaderField:"Accept")
                if displayed == source { request.setValue(snapshot?.etag,forHTTPHeaderField:"If-None-Match") }
                let (data,response) = try await URLSession.shared.data(for:request)
                guard generation == ticket, let http = response as? HTTPURLResponse else { return }
                let now = Date()
                if http.statusCode != 304 || displayed != source {
                    guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
                    let tag = http.value(forHTTPHeaderField:"ETag")
                    let (parsed,bytes) = try await Task.detached(priority:.userInitiated) {
                        let parsed = try FeedSnapshot(data:data,etag:tag,synced:now)
                        let cache = FeedCache(url:source.url,data:data,etag:tag,synced:now)
                        return (parsed,try PropertyListEncoder().encode(cache))
                    }.value
                    guard generation == ticket else { return }
                    publish(parsed,from:source)
                    do {
                        try FileManager.default.createDirectory(at:.applicationSupportDirectory,withIntermediateDirectories:true)
                        try bytes.write(to:source.cache,options:.atomic)
                    } catch { message = "同步成功，离线缓存写入失败。" }
                }
                lastSync = now
                UserDefaults.standard.set(now,forKey:"sync.\(source.id)")
                if source != selected { message = "所选源不可用，已临时切至公开源。" }
                return
            } catch {
                guard generation == ticket else { return }
                if Task.isCancelled { started = false; return }
                if let displayed {
                    message = "同步失败，当前显示「\(displayed.name)」缓存。"
                    return
                }
                message = "暂时无法同步，请检查数据源与网络。"
            }
        }
    }

    nonisolated static func test(_ url:URL) async -> String {
        let start = Date()
        var status = "连接失败"
        do {
            let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:16))
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            status = "HTTP \(code)"
            let payload = try JSONDecoder().decode(FeedPayload.self,from:data)
            status += " · \(payload.items.count) 条"
        } catch { status += " · 无法读取资讯" }
        return "\(status) · \(Int(Date().timeIntervalSince(start)*1000)) ms"
    }
}
