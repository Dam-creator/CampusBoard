import SwiftUI
import PhotosUI

struct FeedSourcesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @State private var edit: FeedSource?
    @State private var showFeedback = false
    @State private var showProfileEditor = false
    @State private var details = ProcessInfo.processInfo.arguments.contains("-preview-details")

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    profileCard
                    syncInstrumentHero
                    UpdateInstrumentCard()
                    quickActionStrip
                    sourceDeckCard
                    ActivityTelemetryCard()
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("服务与数据源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showProfileEditor) { ProfileEditorSheet() }
            .sheet(isPresented: $showFeedback) { FeedbackComposerSheet() }
            .sheet(item: $edit) { source in
                SourceEditor(source: source) { updated in
                    edit = nil
                    Task { await store.save(updated) }
                }
            }
        }
        .tint(CampusPalette.ink(scheme))
    }

    private var profileCard: some View {
        let college = prefs.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? "未设置学院"
        return Button { showProfileEditor = true } label: {
            HStack(spacing: 13) {
                ProfileAvatarBadge(size: 50, onDark: scheme == .dark)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(profile.displayName)
                            .font(.system(size: 17, weight: .bold))
                        Text(college)
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 2.5)
                            .background(CampusPalette.tonal(scheme), in: Capsule())
                    }
                    Text("专属档案 · 昵称与头像用于个性迎新与服务台展示")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("编辑")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(CampusPalette.pillInk(scheme))
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(CampusPalette.pillFill(scheme), in: Capsule())
            }
            .contentShape(Rectangle())
            .glassCard(14)
        }
        .buttonStyle(.plain)
    }

    private var syncInstrumentHero: some View {
        let healthy = store.message == nil
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(store.isLoading ? ink.opacity(0.6) : healthy ? Color(red: 0.44, green: 0.86, blue: 0.65) : Color(red: 0.96, green: 0.72, blue: 0.36))
                    .frame(width: 8, height: 8)
                    .shadow(color: healthy ? Color(red: 0.44, green: 0.86, blue: 0.65).opacity(0.65) : .clear, radius: 5)
                Text(store.isLoading ? "SYNCING TELEMETRY" : healthy ? "ONLINE · BEIJING NODE" : "DEGRADED · CACHED")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(ink.opacity(0.68))
                Spacer()
                Button { Task { await store.refresh() } } label: {
                    HStack(spacing: 5) {
                        if store.isLoading {
                            ProgressView().controlSize(.mini).tint(ink)
                        } else {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold))
                        }
                        Text(store.isLoading ? "同步中" : "刷新")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(ink)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(.white.opacity(0.14), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.7) }
                }
                .buttonStyle(.plain)
                .disabled(store.isLoading)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(store.selected.name)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(ink)
                if let msg = store.message {
                    Text(msg).font(.footnote).foregroundStyle(ink.opacity(0.74))
                } else {
                    Text(store.selected.isBeijing
                         ? "单请求毫秒级同步全校 33 频道 · ETag 零闪烁缓存"
                         : store.selected.url.host ?? "直连北邮官方页面")
                        .font(.footnote).foregroundStyle(ink.opacity(0.66))
                }
            }

            ink.opacity(0.16).frame(height: 0.5)

            HStack(spacing: 0) {
                meterStat(label: "已缓存动态", value: "\(store.entries.count)", unit: "篇")
                ink.opacity(0.14).frame(width: 0.5, height: 28)
                meterStat(label: "活跃频道", value: "\(store.activeChannelCount)", unit: "个")
                ink.opacity(0.14).frame(width: 0.5, height: 28)
                meterStat(
                    label: "最近同步",
                    value: store.lastSync.map { CampusTime.format($0, "HH:mm") } ?? "--:--",
                    unit: ""
                )
            }

            Button {
                withAnimation(.snappy) { details.toggle() }
            } label: {
                HStack {
                    Text("节点与栏目状态")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(ink.opacity(0.78))
                    Spacer()
                    Image(systemName: details ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ink.opacity(0.6))
                }
                .padding(.top, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if details {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(store.endpoints) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text(item.name)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(ink.opacity(0.9))
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Text(store.diagnostics[item.id] ?? (store.isLoading ? "检查中…" : "就绪"))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(ink.opacity(0.62))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(11)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .obsidian(18)
    }

    private func meterStat(label: String, value: String, unit: String) -> some View {
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(ink.opacity(0.58))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .bold, design: .monospaced))
                    .foregroundStyle(ink)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 11))
                        .foregroundStyle(ink.opacity(0.62))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private var quickActionStrip: some View {
        HStack(spacing: 11) {
            Button { showFeedback = true } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 16, weight: .medium))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text("问题反馈")
                        .font(.system(size: 15, weight: .semibold))
                    Text("匿名直达开发者")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(14)
            }
            .buttonStyle(.plain)

            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .byraReplayWelcome, object: nil)
                }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16, weight: .medium))
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text("欢迎引导")
                        .font(.system(size: 15, weight: .semibold))
                    Text("重温新版交互体验")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(14)
            }
            .buttonStyle(.plain)
        }
    }

    private var sourceDeckCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CampusEyebrow(text: "DATA SOURCES · 资讯源路由")
                Spacer()
                Button {
                    edit = FeedSource(name: "", url: FeedSource.beijingMirror.url)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                        Text("自定义").font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(CampusPalette.tonal(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 8) {
                ForEach(store.sources) { source in
                    let active = store.selected.id == source.id
                    HStack(spacing: 11) {
                        Button { Task { await store.select(source) } } label: {
                            HStack(spacing: 11) {
                                ZStack {
                                    Circle()
                                        .strokeBorder(active ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme).opacity(0.45), lineWidth: 1.5)
                                        .frame(width: 18, height: 18)
                                    if active {
                                        Circle()
                                            .fill(CampusPalette.ink(scheme))
                                            .frame(width: 9, height: 9)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(source.name)
                                            .font(.system(size: 14.5, weight: active ? .semibold : .medium))
                                        if source.isBeijing {
                                            Text("默认推荐")
                                                .font(.system(size: 10, weight: .semibold))
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(CampusPalette.pillFill(scheme), in: Capsule())
                                                .foregroundStyle(CampusPalette.pillInk(scheme))
                                        }
                                    }
                                    Text(source.isBeijing
                                         ? "北京节点 · 融合 10 官方栏目 + 33 学院/公众号"
                                         : source.isDefault
                                         ? "手机直连北邮 10 个公开官网页面"
                                         : (source.url.host ?? source.url.absoluteString))
                                        .font(.caption).foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if !source.isBuiltin {
                            Menu {
                                Button("编辑") { edit = source }
                                Button("删除", role: .destructive) { Task { await store.delete(source) } }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, height: 30)
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(
                        active ? CampusPalette.tonal(scheme).opacity(0.82) : CampusPalette.surface(scheme).opacity(0.42),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(active ? CampusPalette.ink(scheme).opacity(0.24) : CampusPalette.border(scheme), lineWidth: 0.8)
                    }
                }
            }

            if store.selected.isDefault {
                CampusHairline()
                Toggle(isOn: Binding(get: { store.supplement }, set: { value in
                    Task { await store.includeSupplement(value) }
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("叠加全校公众号频道").font(.system(size: 14, weight: .medium))
                        Text("补全开启了官网防护的 18 个学院动态").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(CampusPalette.ink(scheme))
            }
        }
        .glassCard(16)
    }
}

private struct UpdateInstrumentCard: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @State private var release: ByraRelease?
    @State private var ipa: URL?
    @State private var status: String?
    @State private var busy = false
    @State private var action: Task<Void, Never>?
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    CampusEyebrow(text: "OTA UPDATE · 无线更新")
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("Byra v\(version)")
                            .font(.system(size: 18, weight: .bold))
                        Text("Build \(build)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    action = Task { await check() }
                } label: {
                    HStack(spacing: 5) {
                        if busy { ProgressView().controlSize(.mini).tint(CampusPalette.pillInk(scheme)) }
                        Text(busy ? "检查中" : "检查更新")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(CampusPalette.pillInk(scheme))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(CampusPalette.pillFill(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }

            if let release {
                CampusHairline()
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("发现新版 v\(release.version)")
                            .font(.system(size: 15, weight: .bold))
                        Text("Build \(release.buildVersion)")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    if let notes = release.localizedDescription {
                        Text(notes).font(.footnote).foregroundStyle(.secondary).lineLimit(5)
                    }
                    HStack(spacing: 9) {
                        Button { install(release) } label: {
                            Label("SideStore 更新", systemImage: "arrow.down.app")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(CampusPalette.pillInk(scheme))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(CampusPalette.pillFill(scheme), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)

                        if let ipa {
                            ShareLink(item: ipa) {
                                Label("分享 IPA", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(CampusPalette.tonal(scheme), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { action = Task { await savePackage(release) } } label: {
                                Label("下载校验 IPA", systemImage: "arrow.down.doc")
                                    .font(.system(size: 13, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(CampusPalette.tonal(scheme), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                        }
                    }
                }
            }

            if let status {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard(16)
        .onDisappear { action?.cancel() }
    }

    @MainActor private func check() async {
        busy = true
        status = nil
        release = nil
        ipa = nil
        defer { busy = false }
        do {
            release = try await ByraRelease.check(version: version, build: build)
            if release == nil { status = "当前已是北京节点最新版本。" }
        } catch { status = "检查失败，" + syncReason(error) }
    }

    @MainActor private func install(_ release: ByraRelease) {
        guard let link = release.installationURL else { status = "安装地址无效"; return }
        openURL(link) { accepted in
            status = accepted ? "已移交 SideStore，请在 Wi-Fi 环境下确认下载与签名。" :
                "未检测到 SideStore，可先下载并校验本地 IPA 后再导入安装。"
        }
    }

    @MainActor private func savePackage(_ release: ByraRelease) async {
        busy = true
        status = "正在从北京节点下载并校验 SHA-256…"
        defer { busy = false }
        do {
            ipa = try await release.download()
            status = "SHA-256 校验通过，可直接分享导入签名工具。"
        } catch { status = "下载未完成，" + syncReason(error) }
    }
}

private struct ActivityTelemetryCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var usage: UsageSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CampusEyebrow(text: "ZERO-PRIVACY TELEMETRY · 隐私仪表")
                Spacer()
                Text(usage.enabled ? "已开启" : "已关闭")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Toggle(isOn: Binding(get: { usage.enabled }, set: { usage.choose($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("匿名总体活跃统计").font(.system(size: 15, weight: .semibold))
                    Text("仅计日活、版本、平台、学院占比与激活日")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(CampusPalette.ink(scheme))
            .disabled(usage.target == nil && !usage.enabled)

            CampusHairline()
            Text("绝不采集学号、教务账号、设备标识、课程笔记或 IP 日志。仅用于了解各学院使用情况并持续改进 Byra，随时可关闭。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(16)
    }
}

private struct SourceEditor: View {
    @Environment(\.colorScheme) private var scheme
    @State var source: FeedSource
    let save: (FeedSource) -> Void
    @State private var address = ""
    @State private var result = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("名称", text: $source.name)
                TextField("https://…/articles.json", text: $address)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                if let url = secureLink(address) {
                    Button("连通性测试") { Task { result = await FeedStore.test(url) } }
                    if !result.isEmpty { Text(result).font(.caption.monospacedDigit()) }
                    Button("保存并切换") { source.url = url; save(source) }
                        .disabled(source.name.trimmingCharacters(in: .whitespaces).isEmpty)
                } else {
                    Text("请输入可公开读取的 HTTPS JSON 地址。").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background { CampusBackdrop() }
            .navigationTitle("自定义数据源")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if !source.name.isEmpty { address = source.url.absoluteString } }
        }
        .tint(CampusPalette.ink(scheme))
    }
}

private struct ProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @EnvironmentObject private var usage: UsageSettings
    @State private var draftName = ""
    @State private var pickedPhoto: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 14) {
                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            ZStack(alignment: .bottomTrailing) {
                                ProfileAvatarBadge(size: 92, onDark: scheme == .dark)
                                Image(systemName: "photo.badge.plus")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(CampusPalette.pillInk(scheme))
                                    .frame(width: 28, height: 28)
                                    .background(CampusPalette.pillFill(scheme), in: Circle())
                            }
                        }
                        .buttonStyle(.plain)

                        Text("轻点头像从相册换图，或挑选下方极简图标")
                            .font(.caption).foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            ForEach(UserProfileStore.presetSymbols, id: \.self) { sym in
                                let active = profile.avatarImage == nil && profile.presetSymbol == sym
                                Button {
                                    profile.clearPhotoAvatar()
                                    profile.presetSymbol = sym
                                } label: {
                                    Image(systemName: sym)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(active ? CampusPalette.pillInk(scheme) : CampusPalette.ink(scheme))
                                        .frame(width: 36, height: 36)
                                        .background(active ? CampusPalette.pillFill(scheme) : CampusPalette.tonal(scheme), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .glassCard(18)

                    VStack(alignment: .leading, spacing: 8) {
                        CampusEyebrow(text: "NICKNAME · 个人昵称")
                        TextField("输入昵称（最多 20 字）", text: $draftName)
                            .padding(12)
                            .background(CampusPalette.tonal(scheme).opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text("头像与昵称用于定制欢迎动画、通行证并在服务台展示，绝不涉及教务账号、密码或笔记。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .glassCard(16)

                    Button {
                        profile.nickname = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
                        profile.syncToServer(collegeRaw: prefs.primaryCollege, enabled: usage.enabled)
                        dismiss()
                    } label: {
                        Text("保存档案")
                            .font(.system(size: 15.5, weight: .semibold))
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
            .navigationTitle("个人档案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            .onAppear { draftName = profile.nickname }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        profile.setAvatarData(data)
                    }
                }
            }
        }
        .tint(CampusPalette.ink(scheme))
    }
}

private struct FeedbackComposerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var category = "bug"
    @State private var message = ""
    @State private var contact = ""
    @State private var sending = false
    @State private var resultText: String?
    @State private var sent = false

    private let categories: [(id: String, title: String)] = [
        ("bug", "功能异常"),
        ("feed", "学院 / 资讯缺失"),
        ("academics", "教务同步"),
        ("feature", "功能建议"),
        ("other", "其他")
    ]

    private struct FeedbackBody: Encodable {
        let platform, version, category, message, contact: String
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        CampusEyebrow(text: "CATEGORY · 反馈分类")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(categories, id: \.id) { item in
                                    Button { category = item.id } label: {
                                        CampusChip(text: item.title, active: category == item.id)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }.glassCard(16)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            CampusEyebrow(text: "DETAILS · 详细说明")
                            Spacer()
                            Text("\(message.trimmingCharacters(in: .whitespacesAndNewlines).count)/600")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        TextEditor(text: $message)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 130)
                            .padding(10)
                            .background(CampusPalette.tonal(scheme).opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Text("至少 3 个字，例如具体页面、缺失学院或复现步骤。")
                            .font(.caption).foregroundStyle(.secondary)
                    }.glassCard(16)

                    VStack(alignment: .leading, spacing: 10) {
                        CampusEyebrow(text: "CONTACT · 联系方式（选填）")
                        TextField("微信号 / 邮箱（不填则完全匿名）", text: $contact)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(11)
                            .background(CampusPalette.tonal(scheme).opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text("仅提交你填写的文本、平台（iOS）与版本号，绝不附带学号、账号或设备标识。")
                            .font(.caption).foregroundStyle(.secondary)
                    }.glassCard(16)

                    if let resultText {
                        HStack(spacing: 8) {
                            Image(systemName: sent ? "checkmark.circle.fill" : "exclamationmark.triangle")
                            Text(resultText).font(.subheadline.weight(.medium))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(0)
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        HStack(spacing: 8) {
                            if sending { ProgressView().controlSize(.small).tint(CampusPalette.pillInk(scheme)) }
                            Text(sent ? "已送达开发者 ✓" : sending ? "发送中…" : "提交反馈")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                        .opacity(sending || sent || message.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 ? 0.45 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(sending || sent || message.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
                }
                .padding(16)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("问题反馈")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sent ? "完成" : "取消") { dismiss() }
                }
            }
        }
        .tint(CampusPalette.ink(scheme))
    }

    @MainActor private func submit() async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3, trimmed.count <= 600 else {
            resultText = "请填写 3 至 600 字的反馈内容。"
            return
        }
        sending = true
        resultText = nil
        defer { sending = false }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.6.0"
        let payload = FeedbackBody(
            platform: "ios",
            version: version,
            category: category,
            message: trimmed,
            contact: String(contact.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        )
        do {
            let data = try JSONEncoder().encode(payload)
            let url = URL(string: "https://\(UsageSettings.embeddedHost)/v1/feedback")!
            let ok = try await PublicHTTP.submitFeedback(data, to: url)
            if ok {
                sent = true
                resultText = "已送达开发者，感谢你的宝贵建议！"
            } else {
                resultText = "提交未成功，请稍后重试。"
            }
        } catch {
            resultText = "发送失败：" + syncReason(error)
        }
    }
}
