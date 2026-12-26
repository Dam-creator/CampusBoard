import SwiftUI

struct FeedSourcesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: FeedStore
    @State private var edit: FeedSource?
    @State private var results = [UUID: String]()
    @State private var updateStatus = ""
    @State private var checkingUpdate = false

    private static let sourceFeedURL = URL(string: "https://dam-creator.github.io/CampusBoard/source.json")!
    private static let updatePageURL = URL(string: "https://dam-creator.github.io/CampusBoard/#updates")!

    private var currentVersion: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "7"
        return "v\(ver) (Build \(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("版本与在线更新") {
                    HStack {
                        Text("当前版本")
                        Spacer()
                        Text(currentVersion).font(.footnote.monospaced()).foregroundStyle(.secondary)
                    }
                    Button {
                        Task { await checkForUpdate() }
                    } label: {
                        HStack {
                            Label(checkingUpdate ? "正在检查最新版本…" : "检查最新版本", systemImage: "arrow.down.circle")
                            Spacer()
                            if checkingUpdate { ProgressView() }
                        }
                    }
                    .disabled(checkingUpdate)
                    if !updateStatus.isEmpty {
                        Text(updateStatus).font(.caption).foregroundStyle(.secondary)
                    }
                    Button {
                        openURL(Self.updatePageURL)
                    } label: {
                        Label("打开官网更新中心与服务页", systemImage: "safari")
                    }
                }
                Section("同步状态") {
                    Text(store.displayed?.name ?? store.selected.name)
                    if store.isLoading { ProgressView() }
                    if let message = store.message { Text(message) }
                    if let date = store.lastSync, date != .distantPast { Text("上次同步  " + CampusTime.format(date, "MM-dd HH:mm:ss")) }
                    Button("立即同步") { Task { await store.refresh() } }.disabled(store.isLoading)
                }
                Section("资讯源") {
                    ForEach(store.sources) { source in
                        VStack(alignment: .leading, spacing: 10) {
                            Button { Task { await store.select(source) } } label: {
                                Label(source.name, systemImage: store.selected.id == source.id ? "checkmark.circle.fill" : "circle")
                            }
                            Text(source.url.absoluteString).font(.caption.monospaced()).foregroundStyle(.secondary)
                            HStack {
                                Button("连通性测试") {
                                    results[source.id] = "测试中…"
                                    Task { results[source.id] = await FeedStore.test(source.url) }
                                }
                                Spacer()
                                if !source.isDefault {
                                    Button("编辑") { edit = source }
                                    Button("删除", role: .destructive) { Task { await store.delete(source) } }
                                }
                            }.font(.subheadline)
                            if let result = results[source.id] { Text(result).font(.caption.monospacedDigit()) }
                        }.buttonStyle(.borderless)
                    }
                    Button("新增 JSON 源", systemImage: "plus") { edit = FeedSource(name: "", url: FeedSource.builtin.url) }
                }
            }.navigationTitle("服务与数据源").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
            .sheet(item: $edit) { source in
                SourceEditor(source: source) { updated in
                    edit = nil; results[updated.id] = nil
                    Task { await store.save(updated) }
                }
            }
        }
    }

    private func checkForUpdate() async {
        checkingUpdate = true
        defer { checkingUpdate = false }
        var req = URLRequest(url: Self.sourceFeedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                updateStatus = "暂无法连接更新源，可点下方前往官网查看。"
                return
            }
            struct RemoteSource: Decodable {
                struct RemoteApp: Decodable {
                    struct RemoteVer: Decodable { let version: String; let buildVersion: String? }
                    let versions: [RemoteVer]
                }
                let apps: [RemoteApp]
            }
            let decoded = try JSONDecoder().decode(RemoteSource.self, from: data)
            if let latest = decoded.apps.first?.versions.first {
                let localVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"
                let localBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "7") ?? 7
                let remoteBuild = Int(latest.buildVersion ?? "0") ?? 0
                if latest.version != localVer || remoteBuild > localBuild {
                    updateStatus = "发现新版本 v\(latest.version)（Build \(latest.buildVersion ?? "—")），前往官网或 SideStore 一键覆盖更新。"
                } else {
                    updateStatus = "已是最新版本 v\(latest.version)（Build \(latest.buildVersion ?? "\(localBuild)")）。"
                }
            } else {
                updateStatus = "已连接更新源，当前为最新版。"
            }
        } catch {
            updateStatus = "检查失败（\(error.localizedDescription)），可稍后重试。"
        }
    }
}

private struct SourceEditor: View {
    @State var source: FeedSource
    let save: (FeedSource) -> Void
    @State private var address = ""
    @State private var result = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("名称", text: $source.name)
                TextField("https://…/articles.json", text: $address).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                if let url = secureLink(address) {
                    Button("连通性测试") { Task { result = await FeedStore.test(url) } }
                    Text(result)
                    Button("保存并切换") { source.url = url; save(source) }.disabled(source.name.trimmingCharacters(in: .whitespaces).isEmpty)
                } else { Text("请输入可公开读取的 HTTPS JSON 地址。").font(.footnote) }
            }.navigationTitle("自定义数据源")
            .onAppear { if !source.name.isEmpty { address = source.url.absoluteString } }
        }
    }
}
