import SwiftUI

struct FeedSourcesView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: FeedStore
    @State private var edit: FeedSource?
    @State private var details = ProcessInfo.processInfo.arguments.contains("-preview-details")

    var body: some View {
        NavigationStack {
            List {
                Section("资讯同步") {
                    Label {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(store.selected.name).font(.headline)
                                if let date = store.lastSync, date != .distantPast {
                                    Text("最近成功  " + CampusTime.format(date, "MM-dd HH:mm") + "  ·  \(store.entries.count) 条")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if store.isLoading { ProgressView() }
                        }
                    } icon: {
                        Image(systemName: store.isLoading ? "icloud" : store.message == nil ? "checkmark.icloud" : "exclamationmark.icloud")
                            .foregroundStyle(store.isLoading ? Color.blue : store.message == nil ? .green : .orange)
                    }
                    if let message = store.message { Text(message).font(.subheadline).foregroundStyle(.secondary) }
                    Button { Task { await store.refresh() } } label: {
                        Label(store.isLoading ? "正在同步…" : "立即同步", systemImage: "arrow.clockwise")
                    }.disabled(store.isLoading)
                    DisclosureGroup(isExpanded: $details) {
                        ForEach(store.endpoints) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.name)
                                Text(store.diagnostics[item.id] ?? (store.isLoading ? "正在检查…" : "等待同步"))
                                    .font(.caption).foregroundStyle(.secondary)
                                if let page = item.page {
                                    Link(page.url.host ?? "打开栏目", destination: page.url).font(.caption)
                                }
                            }.padding(.vertical, 2)
                        }
                    } label: { Label("各栏目状态", systemImage: "list.bullet.rectangle").foregroundStyle(.primary) }
                    .tint(.secondary)
                }
                UpdateSection()
                Section {
                    if store.sources.count > 1 {
                        ForEach(store.sources) { source in
                            HStack {
                                Button { Task { await store.select(source) } } label: {
                                    Label(source.name, systemImage: store.selected.id == source.id ? "checkmark.circle.fill" : "circle")
                                }
                                Spacer()
                                if !source.isDefault {
                                    Menu {
                                        Button("编辑") { edit = source }
                                        Button("删除", role: .destructive) { Task { await store.delete(source) } }
                                    } label: { Image(systemName: "ellipsis.circle") }
                                }
                            }.buttonStyle(.borderless)
                        }
                    }
                    if store.selected.isDefault {
                        Toggle(isOn: Binding(get: { store.supplement }, set: { value in
                            Task { await store.includeSupplement(value) }
                        })) { Label("补充公众号文章", systemImage: "text.bubble") }
                    }
                    Button("添加自定义 JSON 源", systemImage: "plus") { edit = FeedSource(name: "", url: FeedSource.builtin.url) }
                } header: { Text("资讯来源") } footer: {
                    if store.selected.isDefault {
                        Text("默认直连北邮 \(OfficialPage.all.count) 个公开栏目。开启补充后，另从北邮信息差读取公众号文章和活动信息。")
                    } else {
                        Text(store.selected.url.host ?? "自定义源")
                    }
                }
                ActivityPreferences()
            }.tint(.blue).navigationTitle("服务与数据源").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
            .sheet(item: $edit) { source in
                SourceEditor(source: source) { updated in
                    edit = nil
                    Task { await store.save(updated) }
                }
            }
        }
    }
}

private struct UpdateSection: View {
    @Environment(\.openURL) private var openURL
    @State private var release: ByraRelease?
    @State private var ipa: URL?
    @State private var status: String?
    @State private var busy = false
    @State private var action: Task<Void, Never>?
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""

    var body: some View {
        Section {
            LabeledContent {
                Text("v\(version)  (\(build))").monospacedDigit()
            } label: {
                Label("当前版本", systemImage: "info.circle").foregroundStyle(.primary, .secondary)
            }
            Button {
                action = Task { await check() }
            } label: {
                HStack {
                    Label("检查更新", systemImage: "arrow.down.circle")
                    Spacer()
                    if busy { ProgressView() }
                }
            }.disabled(busy)
            if let release {
                VStack(alignment: .leading, spacing: 6) {
                    Text("新版 v\(release.version)  (\(release.buildVersion))").font(.headline)
                    if let notes = release.localizedDescription { Text(notes).font(.footnote).lineLimit(5) }
                }
                Button {
                    install(release)
                } label: {
                    Label("用 SideStore 更新", systemImage: "arrow.down.app")
                }.disabled(busy)
                if let ipa {
                    ShareLink(item: ipa) { Label("保存或分享已校验的 IPA", systemImage: "square.and.arrow.up") }
                } else {
                    Button("下载并校验 IPA", systemImage: "arrow.down.doc") {
                        action = Task { await savePackage(release) }
                    }.disabled(busy)
                }
            }
            if let status { Text(status).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("无线更新") } footer: {
            if release != nil {
                Text("需已配置 SideStore 并连接 Wi-Fi。首次从 Xcode 版切换时可能另装一份，请保留原 App 和本地资料。")
            }
        }.onDisappear { action?.cancel() }
    }

    @MainActor private func check() async {
        busy = true
        status = nil
        release = nil
        ipa = nil
        defer { busy = false }
        do {
            release = try await ByraRelease.check(version: version, build: build)
            if release == nil { status = "没有更新的已发布版本。" }
        } catch { status = "检查失败，" + syncReason(error) }
    }

    @MainActor private func install(_ release: ByraRelease) {
        guard let link = release.installationURL else { status = "安装地址无效"; return }
        openURL(link) { accepted in
            status = accepted ? "请在 SideStore 确认下载与签名安装。" :
                "未能打开 SideStore。可先下载已校验的 IPA，稍后通过签名工具安装。"
        }
    }

    @MainActor private func savePackage(_ release: ByraRelease) async {
        busy = true
        status = "正在下载并校验安装包…"
        defer { busy = false }
        do {
            ipa = try await release.download()
            status = "本地文件的大小和 SHA-256 与更新清单一致。"
        } catch { status = "下载未完成，" + syncReason(error) }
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

private struct ActivityPreferences: View {
    @EnvironmentObject private var usage: UsageSettings

    var body: some View {
        Section {
            if usage.target != nil || usage.allowedHost != nil {
                Toggle("自愿参与使用统计", isOn: Binding(get: { usage.allowedHost != nil },
                                                set: { usage.choose($0) }))
                    .disabled(usage.target == nil && usage.allowedHost == nil)
            } else {
                Label(usage.available ? "统计服务未启用" : "统计服务暂不可用", systemImage: "hand.raised")
                    .foregroundStyle(.secondary)
            }
        } header: { Text("隐私") } footer: {
            if let host = usage.target?.host ?? usage.allowedHost {
                Text("开启后，每个活跃日向 \(host) 发送日期、版本和按日、周、月更换的随机码，仅用于计算活跃安装数。关闭后即停止。不会发送账号、学号、课表或笔记。")
            } else {
                Text("默认关闭。未经你的同意，Byra 不会上报使用统计。")
            }
        }
    }
}
