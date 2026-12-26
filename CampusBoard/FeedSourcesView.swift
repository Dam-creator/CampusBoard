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
                VStack(alignment: .leading, spacing: 13) {
                    profileCard
                    syncInstrumentHero
                    UpdateInstrumentCard()
                    actionRow
                    sourceDeckCard
                    SmartAlertsSwitchCard()
                    PrivacySwitchCard()
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("服务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.fontWeight(.semibold)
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
        let college = prefs.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? "未选学院"
        let subtitle = [profile.grade, college, profile.major].filter { !$0.isEmpty }.joined(separator: " · ")
        return Button { showProfileEditor = true } label: {
            HStack(spacing: 13) {
                ProfileAvatarBadge(size: 46, onDark: scheme == .dark)
                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.displayName)
                        .font(.system(size: 17, weight: .bold))
                    Text(subtitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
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
            HStack(spacing: 8) {
                Circle()
                    .fill(store.isLoading ? ink.opacity(0.55) : healthy ? Color(red: 0.44, green: 0.86, blue: 0.65) : Color(red: 0.96, green: 0.72, blue: 0.36))
                    .frame(width: 7.5, height: 7.5)
                Text(store.selected.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Spacer()
                Button { Task { await store.refresh() } } label: {
                    Group {
                        if store.isLoading { ProgressView().controlSize(.mini).tint(ink) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold)) }
                    }
                    .foregroundStyle(ink)
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.isLoading)
            }

            HStack(spacing: 0) {
                meterStat("\(store.entries.count)", "动态")
                ink.opacity(0.15).frame(width: 0.5, height: 26)
                meterStat("\(store.activeChannelCount)", "频道")
                ink.opacity(0.15).frame(width: 0.5, height: 26)
                meterStat(store.lastSync.map { CampusTime.format($0, "HH:mm") } ?? "--:--", "同步")
            }

            if let msg = store.message {
                Text(msg).font(.caption).foregroundStyle(ink.opacity(0.72))
            }

            if !store.endpoints.isEmpty {
                Button {
                    withAnimation(.snappy) { details.toggle() }
                } label: {
                    HStack {
                        Text("状态明细").font(.caption.weight(.medium)).foregroundStyle(ink.opacity(0.6))
                        Spacer()
                        Image(systemName: details ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(ink.opacity(0.5))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if details {
                    VStack(spacing: 7) {
                        ForEach(store.endpoints) { item in
                            HStack {
                                Text(item.name).font(.caption).foregroundStyle(ink.opacity(0.86)).lineLimit(1)
                                Spacer(minLength: 6)
                                Text(store.diagnostics[item.id] ?? "就绪")
                                    .font(.caption2.monospacedDigit()).foregroundStyle(ink.opacity(0.58)).lineLimit(1)
                            }
                        }
                    }
                    .padding(10)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .obsidian(17)
    }

    private func meterStat(_ value: String, _ label: String) -> some View {
        let ink = CampusPalette.heroInk(scheme)
        return VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .foregroundStyle(ink)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private var actionRow: some View {
        HStack(spacing: 11) {
            Button { showFeedback = true } label: {
                HStack(spacing: 9) {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .font(.system(size: 15, weight: .medium))
                    Text("问题反馈")
                        .font(.system(size: 14.5, weight: .semibold))
                    Spacer()
                }
                .glassCard(14)
            }
            .buttonStyle(.plain)

            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .byraReplayWelcome, object: nil)
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .medium))
                    Text("欢迎动画")
                        .font(.system(size: 14.5, weight: .semibold))
                    Spacer()
                }
                .glassCard(14)
            }
            .buttonStyle(.plain)
        }
    }

    private var sourceDeckCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("数据源").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button {
                    edit = FeedSource(name: "", url: FeedSource.beijingMirror.url)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .background(CampusPalette.tonal(scheme), in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 7) {
                ForEach(store.sources) { source in
                    let active = store.selected.id == source.id
                    HStack(spacing: 10) {
                        Button { Task { await store.select(source) } } label: {
                            HStack(spacing: 11) {
                                ZStack {
                                    Circle()
                                        .strokeBorder(active ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme).opacity(0.4), lineWidth: 1.5)
                                        .frame(width: 17, height: 17)
                                    if active {
                                        Circle().fill(CampusPalette.ink(scheme)).frame(width: 8.5, height: 8.5)
                                    }
                                }
                                Text(source.isDefault ? "北邮官网直连" : source.name)
                                    .font(.system(size: 14.5, weight: active ? .semibold : .medium))
                                Spacer()
                                if source.isBeijing {
                                    Text("推荐")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(CampusPalette.pillInk(scheme))
                                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                                }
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
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, height: 28)
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(
                        active ? CampusPalette.tonal(scheme).opacity(0.85) : CampusPalette.surface(scheme).opacity(0.38),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }
            }

            if store.selected.isDefault {
                CampusHairline()
                Toggle("全校公众号频道", isOn: Binding(get: { store.supplement }, set: { value in
                    Task { await store.includeSupplement(value) }
                }))
                .font(.system(size: 14, weight: .medium))
                .tint(CampusPalette.ink(scheme))
            }
        }
        .glassCard(15)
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
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("v\(version)")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                    Text("B\(build)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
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
                    .padding(.horizontal, 14).padding(.vertical, 7.5)
                    .background(CampusPalette.pillFill(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }

            if let release {
                CampusHairline()
                HStack(spacing: 9) {
                    Button { install(release) } label: {
                        Text("SideStore 升级 v\(release.version)")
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
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 42, height: 38)
                                .background(CampusPalette.tonal(scheme), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { action = Task { await savePackage(release) } } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 42, height: 38)
                                .background(CampusPalette.tonal(scheme), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
            }

            if let status {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard(15)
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
            if release == nil { status = "已是最新版" }
        } catch { status = syncReason(error) }
    }

    @MainActor private func install(_ release: ByraRelease) {
        guard let link = release.installationURL else { return }
        openURL(link) { accepted in
            if !accepted { status = "未检测到 SideStore，可点右侧下载 IPA" }
        }
    }

    @MainActor private func savePackage(_ release: ByraRelease) async {
        busy = true
        status = "下载校验中…"
        defer { busy = false }
        do {
            ipa = try await release.download()
            status = "IPA 校验通过，点右侧分享安装"
        } catch { status = syncReason(error) }
    }
}

private struct SmartAlertsSwitchCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var alerts: CampusNotificationEngine
    @EnvironmentObject private var intel: CampusIntelStore
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences

    var body: some View {
        let colShort = prefs.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
        let label = [profile.grade, colShort, profile.major].filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 10) {
            Toggle("智脑提醒", isOn: Binding(
                get: { alerts.enabled },
                set: { wantOn in Task { _ = await alerts.setOptIn(wantOn) } }
            ))
            .font(.system(size: 14.5, weight: .semibold))
            .tint(CampusPalette.ink(scheme))

            if alerts.enabled {
                Button {
                    alerts.sendPreviewAlert(profileLabel: label.isEmpty ? "北邮同学" : label, topDDL: intel.snapshot?.deadlines.first)
                } label: {
                    Text("试发")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard(14)
        .task { await alerts.refreshAuthorization() }
    }
}

private struct PrivacySwitchCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var usage: UsageSettings

    var body: some View {
        Toggle("匿名活跃统计", isOn: Binding(get: { usage.enabled }, set: { usage.choose($0) }))
            .font(.system(size: 14.5, weight: .semibold))
            .tint(CampusPalette.ink(scheme))
            .disabled(usage.target == nil && !usage.enabled)
            .glassCard(14)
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
                    Button("测速") { Task { result = await FeedStore.test(url) } }
                    if !result.isEmpty { Text(result).font(.caption.monospacedDigit()) }
                    Button("保存") { source.url = url; save(source) }
                        .disabled(source.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background { CampusBackdrop() }
            .navigationTitle("自定义源")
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
    @EnvironmentObject private var academics: AcademicsStore
    @State private var draftName = ""
    @State private var draftMajor = ""
    @State private var pickedPhoto: PhotosPickerItem?

    private var colleges: [Channel] { ChannelCatalog.all.filter { $0.group == .college } }
    private var selectedCollege: Channel { ChannelCatalog.channel(prefs.primaryCollege ?? "北邮信息与通信工程学院") }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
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

                    TextField("昵称", text: $draftName)
                        .font(.system(size: 16, weight: .medium))
                        .padding(14)
                        .glassCard(0)

                    VStack(alignment: .leading, spacing: 9) {
                        Text("年级").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(UserProfileStore.grades, id: \.self) { g in
                                    Button { profile.grade = profile.grade == g ? "" : g } label: {
                                        CampusChip(text: g, active: profile.grade == g)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("学院").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(colleges) { col in
                                    Button {
                                        prefs.setPrimaryCollege(col)
                                        let sug = UserProfileStore.suggestedMajors(for: col.shortName)
                                        if !sug.contains(draftMajor) {
                                            draftMajor = sug.first ?? ""
                                        }
                                    } label: {
                                        CampusChip(text: col.shortName, active: selectedCollege.id == col.id)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("专业方向").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(UserProfileStore.suggestedMajors(for: selectedCollege.shortName), id: \.self) { m in
                                    Button { draftMajor = m } label: {
                                        CampusChip(text: m, active: draftMajor == m)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        TextField("专业方向（可手填）", text: $draftMajor)
                            .font(.system(size: 14.5))
                            .padding(12)
                            .glassCard(0)
                    }

                    Button {
                        profile.nickname = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
                        profile.major = String(draftMajor.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
                        let loggedIn = academics.active && !academics.isDemoMode && !academics.userNo.isEmpty
                        profile.syncToServer(
                            collegeRaw: prefs.primaryCollege,
                            academicsLoggedIn: loggedIn,
                            legacyMonthly: usage.legacyMonthlyToken,
                            enabled: usage.enabled
                        )
                        dismiss()
                    } label: {
                        Text("保存")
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
            .onAppear {
                draftName = profile.nickname
                draftMajor = profile.major
            }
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
        ("bug", "异常"), ("feed", "学院"), ("academics", "教务"), ("feature", "建议"), ("other", "其他")
    ]

    private struct FeedbackBody: Encodable {
        let platform, version, category, message, contact: String
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.id) { item in
                                Button { category = item.id } label: {
                                    CampusChip(text: item.title, active: category == item.id)
                                }.buttonStyle(.plain)
                            }
                        }
                    }

                    TextEditor(text: $message)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 136)
                        .padding(12)
                        .glassCard(0)
                        .overlay(alignment: .topLeading) {
                            if message.isEmpty {
                                Text("写下遇到的问题或建议…")
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 17).padding(.vertical, 20)
                                    .allowsHitTesting(false)
                            }
                        }

                    TextField("联系方式（选填）", text: $contact)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(13)
                        .glassCard(0)

                    if let resultText {
                        Text(resultText).font(.subheadline.weight(.medium)).padding(.horizontal, 4)
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        HStack(spacing: 8) {
                            if sending { ProgressView().controlSize(.small).tint(CampusPalette.pillInk(scheme)) }
                            Text(sent ? "已送达 ✓" : sending ? "发送中…" : "提交")
                                .font(.system(size: 15.5, weight: .semibold))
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
        guard trimmed.count >= 3, trimmed.count <= 600 else { return }
        sending = true
        resultText = nil
        defer { sending = false }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.6.1"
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
            sent = ok
            resultText = ok ? "已送达开发者" : "提交失败，请重试"
        } catch {
            resultText = syncReason(error)
        }
    }
}
