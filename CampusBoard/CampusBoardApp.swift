import SwiftUI
import CoreMotion
import PhotosUI
import UIKit

extension Notification.Name {
    static let byraReplayWelcome = Notification.Name("Byra.ReplayWelcome")
}

// MARK: - User Profile Store (Avatar & Nickname, Synced to Owner Console)

@MainActor final class UserProfileStore: ObservableObject {
    static let presetSymbols = ["sparkles", "cpu", "waveform.path.ecg", "globe.asia.australia", "book.closed", "moon.stars"]
    static let grades = ["大一", "大二", "大三", "大四", "研一", "研二", "研三", "博士"]

    static func suggestedMajors(for collegeShort: String) -> [String] {
        switch collegeShort {
        case "信通院": return ["通信工程", "信息工程", "电子信息科学与技术", "空间信息与数字技术"]
        case "计算机院": return ["计算机科学与技术", "软件工程", "数据科学与大数据", "人工智能"]
        case "人工智能": return ["人工智能", "智能医学工程", "信息工程", "自动化"]
        case "电子院": return ["电子信息工程", "电子科学与技术", "光电信息", "电磁场与无线技术"]
        case "网安院": return ["网络空间安全", "信息安全", "密码科学与技术"]
        case "智自院": return ["机械工程", "机器人工程", "物流工程", "测控技术与仪器"]
        case "集电院": return ["集成电路设计与集成系统", "微电子科学与工程"]
        case "未来学院": return ["元班·信息科技", "计算机类实验班", "通信工程实验班"]
        case "卓工院": return ["新一代电子信息技术", "人工智能工程", "网络安全工程"]
        case "经管院": return ["大数据管理与应用", "金融科技", "电子商务", "工商管理"]
        case "数院": return ["数学与应用数学", "信息与计算科学", "应用统计学"]
        case "理院": return ["应用物理学", "材料科学与工程"]
        case "数媒院": return ["数字媒体技术", "数字媒体艺术", "工业设计", "网络与新媒体"]
        case "人文院": return ["法学", "英语", "汉语言文学", "传播学"]
        case "马院": return ["马克思主义理论"]
        case "国际学院", "国院青年": return ["电信工程及管理", "物联网工程", "智能科学与技术"]
        case "海南学院": return ["信息工程", "数字媒体技术", "人工智能"]
        case "光电院": return ["光电信息科学与工程", "光通信与光网络"]
        case "世纪学院": return ["通信工程", "计算机科学与技术", "数字媒体艺术"]
        default: return ["通信工程", "计算机科学与技术", "人工智能", "电子信息工程"]
        }
    }

    @Published var nickname: String {
        didSet { UserDefaults.standard.set(nickname, forKey: "byra.profile.nickname") }
    }
    @Published var grade: String {
        didSet { UserDefaults.standard.set(grade, forKey: "byra.profile.grade") }
    }
    @Published var major: String {
        didSet { UserDefaults.standard.set(major, forKey: "byra.profile.major") }
    }
    @Published var presetSymbol: String {
        didSet { UserDefaults.standard.set(presetSymbol, forKey: "byra.profile.symbol") }
    }
    @Published private(set) var avatarImage: UIImage?

    private let avatarURL: URL
    let profileID: String

    var displayName: String {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "邮苑同学" : trimmed
    }

    var identityLine: String {
        let parts = [grade, major].filter { !$0.isEmpty }
        return parts.isEmpty ? "BUPT · PASS" : parts.joined(separator: " · ")
    }

    init() {
        let dir = URL.applicationSupportDirectory
        avatarURL = dir.appendingPathComponent("byra-profile-avatar.jpg")
        nickname = UserDefaults.standard.string(forKey: "byra.profile.nickname") ?? ""
        grade = UserDefaults.standard.string(forKey: "byra.profile.grade") ?? ""
        major = UserDefaults.standard.string(forKey: "byra.profile.major") ?? ""
        presetSymbol = UserDefaults.standard.string(forKey: "byra.profile.symbol") ?? "sparkles"
        profileID = InstallIdentity.deviceID()
        if let data = try? Data(contentsOf: avatarURL), let img = UIImage(data: data) {
            avatarImage = img
        }
    }

    private struct ProfileSyncBody: Encodable {
        let device_id, profile_id, nickname, grade, major, avatar_symbol, avatar_b64, platform, device_model, version, college, registered_day: String
        let legacy_monthly: String?
        let academics_logged_in: Bool
    }

    func syncToServer(collegeRaw: String? = nil, academicsLoggedIn: Bool = false, legacyMonthly: String? = nil, enabled: Bool = true) {
        guard enabled, !UsageSettings.isSimulatedEnvironment else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.7.0"
        let collegeKey = collegeRaw ?? UserDefaults.standard.string(forKey: "primaryCollege")
        let collegeLabel = collegeKey.map { ChannelCatalog.channel($0).shortName } ?? "未设置"
        let regDay = InstallIdentity.firstInstallDay()
        let thumbB64: String
        if let img = avatarImage {
            let small = Self.squareCropResize(img, side: 128)
            let jpg = small.jpegData(compressionQuality: 0.72) ?? Data()
            thumbB64 = jpg.count <= 36000 ? jpg.base64EncodedString() : ""
        } else {
            thumbB64 = ""
        }
        let body = ProfileSyncBody(
            device_id: profileID,
            profile_id: profileID,
            nickname: displayName,
            grade: grade,
            major: major,
            avatar_symbol: presetSymbol,
            avatar_b64: thumbB64,
            platform: "ios",
            device_model: InstallIdentity.readableDeviceModel(),
            version: version,
            college: collegeLabel,
            registered_day: regDay,
            legacy_monthly: legacyMonthly,
            academics_logged_in: academicsLoggedIn
        )
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(body),
                  let url = URL(string: "https://\(UsageSettings.embeddedHost)/v1/profile") else { return }
            _ = try? await PublicHTTP.submitProfile(data, to: url)
        }
    }

    func setAvatarData(_ data: Data) {
        guard let raw = UIImage(data: data) else { return }
        let resized = Self.squareCropResize(raw, side: 320)
        if let jpeg = resized.jpegData(compressionQuality: 0.86) {
            try? FileManager.default.createDirectory(at: avatarURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? jpeg.write(to: avatarURL, options: .atomic)
        }
        avatarImage = resized
    }

    func clearPhotoAvatar() {
        try? FileManager.default.removeItem(at: avatarURL)
        avatarImage = nil
    }

    private static func squareCropResize(_ image: UIImage, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            let w = image.size.width
            let h = image.size.height
            let scale = max(side / max(1, w), side / max(1, h))
            let drawW = w * scale
            let drawH = h * scale
            image.draw(in: CGRect(x: (side - drawW) / 2, y: (side - drawH) / 2, width: drawW, height: drawH))
        }
    }
}

struct ProfileAvatarBadge: View {
    @EnvironmentObject private var profile: UserProfileStore
    let size: CGFloat
    var onDark: Bool = true

    var body: some View {
        Group {
            if let img = profile.avatarImage {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: onDark ? [Color(white: 0.28), Color(white: 0.13)] : [Color(white: 0.22), Color(white: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: profile.presetSymbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            Circle().strokeBorder(onDark ? .white.opacity(0.30) : .black.opacity(0.14), lineWidth: 0.9)
        }
    }
}

// MARK: - App Root

@MainActor final class CampusNavigation: ObservableObject {
    @Published var tab = 0
    @Published var requestedAcademicsTab: Int?

    func academics(_ section: Int) {
        requestedAcademicsTab = section
        tab = 2
    }
}

private struct WelcomeSession: Identifiable {
    let id = UUID()
    let startAct: Int
}

@main
struct CampusBoardApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("welcome.v270.seen") private var seenWelcome = false
    @StateObject private var updates = ReleaseReminder()
    @StateObject private var notice = ServiceNoticeStore()
    @StateObject private var intel = CampusIntelStore()
    @StateObject private var alerts = CampusNotificationEngine()
    @StateObject private var usage = UsageSettings()
    @StateObject private var profile = UserProfileStore()
    @StateObject private var feed = FeedStore()
    @StateObject private var channels = ChannelPreferences()
    @StateObject private var academics = AcademicsStore()
    @StateObject private var notebooks = CourseNotebookStore()
    @StateObject private var navigation = CampusNavigation()
    @StateObject private var tasks = TaskStore(defaults: demo ? UserDefaults(suiteName: "CampusBoard.Demo")! : .standard)
    @State private var welcomeSession: WelcomeSession?
    @State private var greetingToast: String?
    @State private var showAlertPrompt = false
    #if DEBUG
    @State private var showPreviewSources = false
    @State private var previewAgentTab: Int?
    @State private var previewAgentQuery: String?
    #endif
    private static let demo = ProcessInfo.processInfo.arguments.contains("-demo-academics")
    private var isAcademicsLoggedIn: Bool { academics.active && !academics.isDemoMode && !academics.userNo.isEmpty }

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .top) {
                TabView(selection: $navigation.tab) {
                    FeedView()
                        .tabItem { Label("今日", systemImage: "square.grid.2x2") }
                        .tag(0)
                    ChannelsView()
                        .tabItem { Label("频道", systemImage: "globe") }
                        .tag(1)
                    AcademicsView(requestedTab: $navigation.requestedAcademicsTab)
                        .tabItem { Label("教务", systemImage: "calendar") }
                        .tag(2)
                    NotebooksHubView()
                        .tabItem { Label("笔记", systemImage: "book.pages") }
                        .tag(3)
                    ChecklistView()
                        .tabItem { Label("待办", systemImage: "checkmark.square") }
                        .tag(4)
                }
                .environmentObject(usage)
                .environmentObject(notice)
                .environmentObject(intel)
                .environmentObject(alerts)
                .environmentObject(profile)
                .modifier(ReleaseNotice(reminder: updates))
                .environmentObject(feed).environmentObject(channels).environmentObject(academics)
                .environmentObject(notebooks).environmentObject(tasks).environmentObject(navigation)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(.primary)

                if let toastPayload = alerts.liveToast {
                    LiveAlertToastBanner(payload: toastPayload) { alerts.dismissToast() }
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(100)
                } else if let toast = greetingToast {
                    HStack(spacing: 8) {
                        ProfileAvatarBadge(size: 20, onDark: true).environmentObject(profile)
                        Text(toast).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                            .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.7) }
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    )
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
                }
            }
            .fullScreenCover(item: $welcomeSession) { session in
                ByraWelcomeCinema(initialAct: session.startAct) {
                    seenWelcome = true
                    welcomeSession = nil
                    let loggedIn = isAcademicsLoggedIn
                    profile.syncToServer(
                        collegeRaw: channels.primaryCollege,
                        academicsLoggedIn: loggedIn,
                        legacyMonthly: usage.legacyMonthlyToken,
                        enabled: usage.enabled
                    )
                    Task { await usage.foreground(force: true, academicsLoggedIn: loggedIn) }
                    Task {
                        await refreshIntelligence(force: true)
                        await alerts.refreshAuthorization()
                        if alerts.shouldPromptOptIn {
                            try? await Task.sleep(for: .milliseconds(700))
                            if welcomeSession == nil { showAlertPrompt = true }
                        }
                    }
                    triggerGreetingToast()
                }
                .environmentObject(profile)
                .environmentObject(channels)
            }
            .sheet(isPresented: $showAlertPrompt) {
                SmartAlertPromptSheet(
                    onEnabled: {
                        if let snap = intel.snapshot {
                            alerts.syncIntelAlerts(deadlines: snap.deadlines, alerts: snap.alerts ?? [])
                        }
                        let colShort = channels.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
                        let lbl = [profile.grade, colShort, profile.major].filter { !$0.isEmpty }.joined(separator: " · ")
                        alerts.sendPreviewAlert(profileLabel: lbl.isEmpty ? "全校默认视角" : lbl, topDDL: intel.snapshot?.deadlines.first)
                    },
                    onLater: {}
                )
                .environmentObject(alerts)
            }
            #if DEBUG
            .sheet(isPresented: $showPreviewSources) {
                FeedSourcesView()
                    .environmentObject(feed)
                    .environmentObject(profile)
                    .environmentObject(channels)
                    .environmentObject(usage)
                    .environmentObject(academics)
                    .environmentObject(alerts)
                    .environmentObject(intel)
            }
            .sheet(isPresented: Binding(get: { previewAgentTab != nil }, set: { if !$0 { previewAgentTab = nil } })) {
                ByraAgentView(initialTab: previewAgentTab ?? 0, initialQuery: previewAgentQuery)
                    .environmentObject(intel)
                    .environmentObject(feed)
                    .environmentObject(channels)
                    .environmentObject(profile)
                    .environmentObject(tasks)
                    .environmentObject(alerts)
            }
            #endif
            .onReceive(NotificationCenter.default.publisher(for: .byraReplayWelcome)) { _ in
                welcomeSession = WelcomeSession(startAct: 0)
            }
            .onChange(of: academics.syncToken, initial: true) { _, _ in
                notebooks.absorbCurriculum(from: academics)
            }
            .onChange(of: academics.userNo) { _, _ in
                syncIdentityState()
            }
            .onChange(of: channels.primaryCollege) { _, _ in
                syncIdentityState()
                Task { await refreshIntelligence(force: true) }
            }
            .onChange(of: profile.grade) { _, _ in
                Task { await refreshIntelligence(force: true) }
            }
            .onChange(of: profile.major) { _, _ in
                Task { await refreshIntelligence(force: true) }
            }
            .onChange(of: notice.current) { _, incoming in
                if let incoming { alerts.notifyBroadcastIfNeeded(incoming) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await feed.load() }
                    checkServices()
                }
            }
            .task {
                let args = ProcessInfo.processInfo.arguments
                #if DEBUG
                if let pIdx = args.firstIndex(of: "-preview-profile"), pIdx + 1 < args.count {
                    let parts = args[pIdx + 1].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                    if parts.count >= 3 {
                        profile.grade = parts[0]
                        if !parts[1].isEmpty { channels.setPrimaryCollege(ChannelCatalog.channel(parts[1])) }
                        profile.major = parts[2]
                        if parts.count >= 4, !parts[3].isEmpty { profile.nickname = parts[3] }
                    }
                }
                #endif
                if let idx = args.firstIndex(of: "-preview-welcome"), idx + 1 < args.count, let act = Int(args[idx + 1]) {
                    welcomeSession = WelcomeSession(startAct: act)
                    return
                }
                #if DEBUG
                if args.contains("-preview-sources") {
                    seenWelcome = true
                    await feed.load()
                    showPreviewSources = true
                    return
                }
                if let idx = args.firstIndex(of: "-preview-agent"), idx + 1 < args.count, let tab = Int(args[idx + 1]) {
                    seenWelcome = true
                    if let qIdx = args.firstIndex(of: "-preview-agent-ask"), qIdx + 1 < args.count {
                        previewAgentQuery = args[qIdx + 1]
                    }
                    await refreshIntelligence(force: true)
                    previewAgentTab = tab
                    return
                }
                if args.contains("-preview-alert-toast") {
                    seenWelcome = true
                    await feed.load()
                    await refreshIntelligence(force: true)
                    let colShort = channels.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
                    let lbl = [profile.grade, colShort, profile.major].filter { !$0.isEmpty }.joined(separator: " · ")
                    alerts.sendPreviewAlert(profileLabel: lbl, topDDL: intel.snapshot?.deadlines.first)
                    return
                }
                #endif
                if Self.demo {
                    academics.preview()
                    notebooks.seedDemoContentIfNeeded(academics: academics)
                    if tasks.tasks.isEmpty {
                        tasks.save(CampusTask(title: "模电实验报告", dueDate: .now, sourceKind: .manual))
                        tasks.save(CampusTask(title: "创新学分申报", dueDate: .now.addingTimeInterval(86400), sourceKind: .manual))
                        tasks.save(CampusTask(title: "通信原理预习", dueDate: .now.addingTimeInterval(3 * 86400), sourceKind: .manual))
                    }
                    if let idx = args.firstIndex(of: "-demo-tab"), idx + 1 < args.count, let t = Int(args[idx + 1]) {
                        navigation.tab = t
                    }
                    if let idx = args.firstIndex(of: "-demo-acad"), idx + 1 < args.count, let a = Int(args[idx + 1]) {
                        navigation.academics(a)
                    }
                    if args.contains("-demo-open-course") { navigation.tab = 3 }
                } else if !seenWelcome {
                    welcomeSession = WelcomeSession(startAct: 0)
                }
                checkServices()
                await feed.load()
                if !Self.demo, welcomeSession == nil {
                    await alerts.refreshAuthorization()
                    if alerts.shouldPromptOptIn {
                        try? await Task.sleep(for: .milliseconds(900))
                        if welcomeSession == nil { showAlertPrompt = true }
                    }
                }
            }
        }
    }

    private func triggerGreetingToast() {
        let hour = CampusTime.calendar.component(.hour, from: .now)
        let who = profile.displayName
        let msg: String
        switch hour {
        case 5..<11: msg = "早安，\(who)"
        case 11..<14: msg = "午安，\(who)"
        case 14..<18: msg = "下午好，\(who)"
        case 18..<22: msg = "晚上好，\(who)"
        default: msg = "夜深了，\(who)"
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { greetingToast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            withAnimation(.easeOut(duration: 0.35)) { greetingToast = nil }
        }
    }

    private func syncIdentityState() {
        guard !Self.demo, !UsageSettings.isSimulatedEnvironment else { return }
        let loggedIn = isAcademicsLoggedIn
        usage.syncState(academicsLoggedIn: loggedIn)
        profile.syncToServer(
            collegeRaw: channels.primaryCollege,
            academicsLoggedIn: loggedIn,
            legacyMonthly: usage.legacyMonthlyToken,
            enabled: usage.enabled
        )
    }

    private func refreshIntelligence(force: Bool = false) async {
        let colShort = channels.primaryCollege.map { ChannelCatalog.channel($0).shortName } ?? ""
        await intel.load(
            grade: profile.grade,
            college: colShort,
            major: profile.major,
            follows: Array(channels.followedAccounts),
            force: force
        )
        if let snap = intel.snapshot {
            alerts.syncIntelAlerts(deadlines: snap.deadlines, alerts: snap.alerts ?? [])
        }
    }

    private func checkServices() {
        guard !Self.demo else { return }
        let loggedIn = isAcademicsLoggedIn
        Task { await updates.foreground() }
        Task {
            await notice.foreground()
            if let incoming = notice.current {
                alerts.notifyBroadcastIfNeeded(incoming)
            }
        }
        Task { await refreshIntelligence(force: false) }
        Task { await usage.foreground(academicsLoggedIn: loggedIn) }
        profile.syncToServer(
            collegeRaw: channels.primaryCollege,
            academicsLoggedIn: loggedIn,
            legacyMonthly: usage.legacyMonthlyToken,
            enabled: usage.enabled
        )
    }
}

private struct CampusRoot: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .background { CampusBackdrop() }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .toolbar(.hidden, for: .navigationBar)
    }
}

extension View {
    func campusRoot() -> some View { modifier(CampusRoot()) }
}

// MARK: - Flagship 4-Act Kinetic Welcome Cinema (Minimal Typography, Real Motion & 3D Spinning Metallic Pass)

@MainActor
private final class TitaniumGyro: ObservableObject {
    @Published var roll: Double = 0
    @Published var pitch: Double = 0
    private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let att = motion?.attitude else { return }
            self.roll = max(-0.6, min(0.6, att.roll))
            self.pitch = max(-0.6, min(0.6, att.pitch - 0.65))
        }
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }
}

private struct ByraWelcomeCinema: View {
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @StateObject private var gyro = TitaniumGyro()

    let initialAct: Int
    let onFinish: () -> Void

    @State private var act: Int
    @State private var draftName = ""
    @State private var pickedPhoto: PhotosPickerItem?
    @FocusState private var nameFocused: Bool

    // Act 0 kinetic convergence
    @State private var markConverged = false
    @State private var titleVisible = false

    // Act 2 animated miniature walkthrough beat (0: Feed->Task, 1: Timetable->Snap Board, 2: Liquid Tab Bar)
    @State private var demoBeat = 0

    // Act 3 3D gravity-drop spinning metallic pass physics
    @State private var passDropped = false
    @State private var passSpinY: Double = 220
    @State private var passTiltX: Double = 32
    @State private var passLightMetal = false
    @State private var passDragY: CGFloat = 0

    init(initialAct: Int, onFinish: @escaping () -> Void) {
        self.initialAct = initialAct
        self.onFinish = onFinish
        _act = State(initialValue: initialAct)
    }

    private var colleges: [Channel] { ChannelCatalog.all.filter { $0.group == .college } }
    private var selectedCollege: Channel { ChannelCatalog.channel(prefs.primaryCollege ?? "北邮信息与通信工程学院") }

    var body: some View {
        ZStack {
            LiquidSilkFluidCanvas(act: act)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Minimal top bar: 4 ultra-thin progress ticks + quiet skip
                HStack {
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            Capsule()
                                .fill(i <= act ? Color.white : Color.white.opacity(0.20))
                                .frame(width: i == act ? 24 : 6, height: 3.5)
                                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: act)
                        }
                    }
                    Spacer()
                    Button("跳过") {
                        commitName()
                        haptic(.light)
                        onFinish()
                    }
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)

                Spacer(minLength: 10)

                ZStack {
                    if act == 0 {
                        actZeroAwakening
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    } else if act == 1 {
                        actOneIdentity
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 26)),
                                                    removal: .opacity.combined(with: .offset(y: -26))))
                    } else if act == 2 {
                        actTwoLiveWalkthrough
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 36)),
                                                    removal: .opacity.combined(with: .offset(x: -36))))
                    } else {
                        actThreeMetallicPass
                            .transition(.opacity)
                    }
                }
                .animation(.spring(response: 0.56, dampingFraction: 0.84), value: act)

                Spacer(minLength: 10)

                bottomBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            draftName = profile.nickname
            act = initialAct
            gyro.start()
            if act == 0 { playAwakening() }
            if act == 3 { triggerPassDrop() }
        }
        .onDisappear { gyro.stop() }
        .onChange(of: act) { _, next in
            if next == 0 { playAwakening() }
            if next == 2 { demoBeat = 0 }
            if next == 3 { triggerPassDrop() }
        }
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    profile.setAvatarData(data)
                    haptic(.medium)
                }
            }
        }
    }

    // MARK: Act 0 · Liquid Particle Convergence & Byra Awakening (Zero Clutter)
    private var actZeroAwakening: some View {
        VStack(spacing: 32) {
            ZStack {
                // Expanding concentric precision pulse rings
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    Canvas { c, size in
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        for i in 0..<3 {
                            let p = (t * 0.42 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            let r = 48.0 + p * 105.0
                            let alpha = (1.0 - p) * 0.24
                            c.stroke(
                                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                                with: .color(.white.opacity(alpha)),
                                lineWidth: 1.0
                            )
                        }
                        // Orbiting silver dust motes spiraling in on convergence
                        for k in 0..<12 {
                            let baseAngle = Double(k) * (.pi * 2 / 12) + t * 0.55
                            let orbitR = markConverged ? (76.0 + sin(t * 1.4 + Double(k)) * 8.0) : 145.0
                            let pt = CGPoint(x: center.x + cos(baseAngle) * orbitR, y: center.y + sin(baseAngle) * orbitR)
                            let sz = k % 3 == 0 ? 3.2 : 2.0
                            c.fill(Path(ellipseIn: CGRect(x: pt.x - sz / 2, y: pt.y - sz / 2, width: sz, height: sz)),
                                   with: .color(.white.opacity(markConverged ? 0.55 : 0.15)))
                        }
                    }
                    .frame(width: 280, height: 280)
                }

                // 3D Sculpted Brushed Titanium Emblem
                ByraVectorMark()
                    .frame(width: 108, height: 108)
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.55), .clear, .white.opacity(0.22)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.1
                            )
                    }
                    .shadow(color: .white.opacity(0.14), radius: 24)
                    .shadow(color: .black.opacity(0.7), radius: 26, y: 14)
                    .rotation3DEffect(.degrees(markConverged ? gyro.roll * 16 : -55), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                    .rotation3DEffect(.degrees(markConverged ? -gyro.pitch * 14 : 24), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                    .scaleEffect(markConverged ? 1.0 : 0.45)
                    .opacity(markConverged ? 1.0 : 0.0)
            }

            VStack(spacing: 10) {
                Text("Byra")
                    .font(.system(size: 46, weight: .bold))
                    .tracking(-1.0)
                    .foregroundStyle(.white)
                Text("北邮 · 一处即达")
                    .font(.system(size: 16, weight: .medium))
                    .tracking(2.0)
                    .foregroundStyle(.white.opacity(0.54))
            }
            .offset(y: titleVisible ? 0 : 18)
            .opacity(titleVisible ? 1 : 0)
        }
    }

    private func playAwakening() {
        markConverged = false
        titleVisible = false
        withAnimation(.spring(response: 0.9, dampingFraction: 0.72).delay(0.12)) {
            markConverged = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        withAnimation(.spring(response: 0.75, dampingFraction: 0.85).delay(0.45)) {
            titleVisible = true
        }
    }

    // MARK: Act 1 · Ultra-Minimal Avatar & Nickname (Zero Explanatory Fluff)
    private var actOneIdentity: some View {
        VStack(spacing: 32) {
            Text("你的名字")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)

            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                        Circle()
                            .strokeBorder(.white.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                            .frame(width: 132, height: 132)
                            .rotationEffect(.degrees(ctx.date.timeIntervalSinceReferenceDate * 10))
                    }
                    ProfileAvatarBadge(size: 112, onDark: true)
                        .shadow(color: .black.opacity(0.55), radius: 22, y: 10)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(white: 0.08))
                                .frame(width: 30, height: 30)
                                .background(.white, in: Circle())
                                .offset(x: 2, y: 2)
                        }
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                ForEach(UserProfileStore.presetSymbols, id: \.self) { sym in
                    let active = profile.avatarImage == nil && profile.presetSymbol == sym
                    Button {
                        haptic(.light)
                        profile.clearPhotoAvatar()
                        profile.presetSymbol = sym
                    } label: {
                        Image(systemName: sym)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.72))
                            .frame(width: 38, height: 38)
                            .background(active ? Color.white : Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 10) {
                TextField("输入昵称", text: $draftName)
                    .focused($nameFocused)
                    .font(.system(size: 24, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .submitLabel(.done)
                    .onSubmit {
                        commitName()
                        act = 2
                    }
                Rectangle()
                    .fill(.white.opacity(nameFocused ? 0.55 : 0.18))
                    .frame(width: 210, height: 1)
                    .animation(.easeOut(duration: 0.2), value: nameFocused)
            }
            .padding(.top, 4)

            // Crisp single-row grade stage selector for smart sorting & DDL filtering
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(UserProfileStore.grades, id: \.self) { g in
                        let active = profile.grade == g
                        Button {
                            haptic(.light)
                            profile.grade = active ? "" : g
                        } label: {
                            Text(g)
                                .font(.system(size: 13, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.76))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(active ? Color.white : Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { nameFocused = false }
    }

    // MARK: Act 2 · Real Animated Miniature Interactive Walkthrough (Spotlight ✨ Entry -> Agent -> Notes -> Tab)
    private var actTwoLiveWalkthrough: some View {
        VStack(spacing: 22) {
            Group {
                if demoBeat == 0 {
                    HStack(spacing: 6) {
                        Text("点右上角")
                        Image(systemName: "sparkles").font(.system(size: 20, weight: .semibold))
                        Text("开启智脑")
                    }
                } else {
                    Text(demoBeat == 1 ? "点课表 · 拍板书入册" : "五栏液态 · 丝滑直达")
                }
            }
            .font(.system(size: 25, weight: .bold))
            .foregroundStyle(.white)
            .animation(.snappy, value: demoBeat)

            // Sleek miniature iPhone glass frame playing live kinetic choreography
            MiniaturePhoneStage(beat: demoBeat) {
                haptic(.light)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.84)) {
                    demoBeat = (demoBeat + 1) % 3
                }
            }
            .frame(width: 266, height: 408)

            // Crisp 3-pill beat switcher
            HStack(spacing: 8) {
                ForEach(["邮苑智脑", "课表笔记", "液态导航"].indices, id: \.self) { i in
                    let titles = ["邮苑智脑", "课表笔记", "液态导航"]
                    let active = demoBeat == i
                    Button {
                        haptic(.light)
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { demoBeat = i }
                    } label: {
                        Text(titles[i])
                            .font(.system(size: 12.5, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.68))
                            .padding(.horizontal, 13).padding(.vertical, 7)
                            .background(active ? Color.white : Color.white.opacity(0.09), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Act 3 · 3D Gravity-Drop & Spinning Brushed Metallic Titanium Pass Card
    private var actThreeMetallicPass: some View {
        VStack(spacing: 22) {
            Text("你的校园通行证")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)

            // 3D Dropping + Spinning Machined Titanium Card
            MachinedMetallicPassCard(
                college: selectedCollege,
                lightMetal: passLightMetal,
                gyroRoll: gyro.roll,
                gyroPitch: gyro.pitch
            )
            .frame(height: 226)
            .padding(.horizontal, 22)
            .offset(y: passDropped ? passDragY : -480)
            .rotation3DEffect(.degrees(passSpinY + gyro.roll * 20), axis: (x: 0.08, y: 1, z: 0.04), perspective: 0.52)
            .rotation3DEffect(.degrees(passTiltX - gyro.pitch * 15), axis: (x: 1, y: 0, z: 0), perspective: 0.52)
            .scaleEffect(passDropped ? 1.0 : 0.78)
            .opacity(passDropped ? 1.0 : 0.0)
            .onTapGesture {
                // Tap card to 3D spin-flip between Smoked Black Titanium & Brushed Silver Titanium!
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.spring(response: 0.75, dampingFraction: 0.72)) {
                    passSpinY += 360
                    passLightMetal.toggle()
                }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if value.translation.height < 0 {
                            passDragY = max(-140, value.translation.height * 0.65)
                        }
                    }
                    .onEnded { value in
                        if value.translation.height < -70 {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            withAnimation(.easeIn(duration: 0.25)) {
                                passDragY = -520
                                passSpinY += 90
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { onFinish() }
                        } else {
                            withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) { passDragY = 0 }
                        }
                    }
            )

            // Single-row college selector — each tap spins the 3D metallic card and engraves the college
            VStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(colleges) { col in
                            let active = selectedCollege.id == col.id
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                prefs.setPrimaryCollege(col)
                                let majors = UserProfileStore.suggestedMajors(for: col.shortName)
                                if !majors.contains(profile.major) {
                                    profile.major = majors.first ?? ""
                                }
                                withAnimation(.spring(response: 0.65, dampingFraction: 0.72)) {
                                    passSpinY += 360
                                }
                            } label: {
                                Text(col.shortName)
                                    .font(.system(size: 13, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.75))
                                    .padding(.horizontal, 13).padding(.vertical, 8)
                                    .background(active ? Color.white : Color.white.opacity(0.09), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 22)
                }

                // Matching major / direction rail for college-aware neural ranking
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(UserProfileStore.suggestedMajors(for: selectedCollege.shortName), id: \.self) { m in
                            let active = profile.major == m
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                profile.major = active ? "" : m
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                                    passTiltX = active ? 0 : 8
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                    withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { passTiltX = 0 }
                                }
                            } label: {
                                Text(m)
                                    .font(.system(size: 12, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.65))
                                    .padding(.horizontal, 12).padding(.vertical, 6.5)
                                    .background(active ? Color.white.opacity(0.92) : Color.white.opacity(0.06), in: Capsule())
                                    .overlay { Capsule().strokeBorder(.white.opacity(active ? 0 : 0.14), lineWidth: 0.6) }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 22)
                }
            }

            Text("轻点翻转 · 上滑进入")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.42))
        }
    }

    private func triggerPassDrop() {
        passDropped = false
        passDragY = 0
        passSpinY = 230
        passTiltX = 34
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            withAnimation(.spring(response: 0.92, dampingFraction: 0.66)) {
                passDropped = true
                passSpinY = 0
                passTiltX = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.56) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if act > 0 {
                Button {
                    haptic(.light)
                    act -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 52)
                        .background(.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
            }

            Button {
                if act == 1 {
                    nameFocused = false
                    commitName()
                }
                if act < 3 {
                    haptic(.medium)
                    act += 1
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    withAnimation(.easeIn(duration: 0.25)) {
                        passDragY = -520
                        passSpinY += 90
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { onFinish() }
                }
            } label: {
                Text(act == 0 ? "开始" : act < 3 ? "继续" : "进入 Byra")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(white: 0.06))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(.white, in: Capsule())
                    .shadow(color: .white.opacity(0.16), radius: 16, y: 6)
            }
            .buttonStyle(.plain)
        }
    }

    private func commitName() {
        profile.nickname = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

// MARK: - Act 2 Live Animated Miniature Phone Cinema

private struct MiniaturePhoneStage: View {
    let beat: Int
    let onTapAdvance: () -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let cycle = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4.2) / 4.2
            ZStack {
                // Machined phone chassis
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(Color(white: 0.07))
                    .overlay {
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.08), .white.opacity(0.22)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.2
                            )
                    }
                    .shadow(color: .black.opacity(0.6), radius: 26, y: 14)

                VStack(spacing: 0) {
                    // Dynamic island pill
                    Capsule()
                        .fill(.black)
                        .frame(width: 68, height: 18)
                        .padding(.top, 10)
                        .padding(.bottom, 10)

                    // Live animated screen content
                    ZStack {
                        if beat == 0 {
                            miniFeedAnimation(p: cycle)
                        } else if beat == 1 {
                            miniTimetableToCameraAnimation(p: cycle)
                        } else {
                            miniLiquidTabAnimation(p: cycle)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .padding(.horizontal, 12)

                    // Miniature floating liquid glass tab bar
                    miniTabBar(activeIndex: beat == 0 ? 0 : beat == 1 ? (cycle > 0.45 ? 3 : 2) : Int(cycle * 5) % 5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTapAdvance)
        }
    }

    private func miniFeedAnimation(p: Double) -> some View {
        let tapped = p > 0.25 && p < 0.42
        let sheetOpen = p >= 0.42
        let added = p > 0.72
        let ringScale = 1.0 + (p * 3.0).truncatingRemainder(dividingBy: 1.0) * 0.9
        let ringAlpha = max(0, 1.0 - (p * 3.0).truncatingRemainder(dividingBy: 1.0)) * 0.75

        return ZStack(alignment: .top) {
            // Miniature Home Screen highlighting the top-right ✨ icon
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 5) {
                    Text("今日邮苑")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    // Spotlighted ✨ button (exact position as real Homepage!)
                    ZStack {
                        if !sheetOpen {
                            Circle()
                                .stroke(.white.opacity(ringAlpha), lineWidth: 1.4)
                                .frame(width: 24, height: 24)
                                .scaleEffect(ringScale)
                        }
                        Circle()
                            .fill(sheetOpen ? Color.white.opacity(0.14) : Color.white)
                            .frame(width: 24, height: 24)
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(sheetOpen ? .white : Color(white: 0.08))
                    }
                    .scaleEffect(tapped ? 0.86 : 1.0)

                    ForEach(["magnifyingglass", "icloud"], id: \.self) { ico in
                        Image(systemName: ico)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                            .frame(width: 22, height: 22)
                            .background(.white.opacity(0.08), in: Circle())
                    }
                }
                .padding(.top, 2)

                // Clean callout pointer targeting top-right ✨ before sheet opens
                if !sheetOpen {
                    HStack {
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("点这里开智脑")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(Color(white: 0.08))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(.white, in: Capsule())
                        .shadow(color: .white.opacity(0.28), radius: 10)
                        .padding(.trailing, 34)
                    }
                    .transition(.opacity)
                }

                // Miniature Bento + Smart Sorted Feed preview
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.11))
                        .frame(height: 68)
                        .overlay(alignment: .topLeading) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("通信原理").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                                Text("教三 · 305").font(.system(size: 8.5)).foregroundStyle(.white.opacity(0.55))
                            }
                            .padding(8)
                        }
                    VStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.07)).frame(height: 30)
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.07)).frame(height: 30)
                    }
                }

                HStack(spacing: 5) {
                    Text("✦ 智能")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(white: 0.08))
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(.white, in: Capsule())
                    Text("最新")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(.white.opacity(0.08), in: Capsule())
                }

                miniNoticeRow(tag: "✦ 信通院", title: "前沿通信论坛报名", accent: true, added: false)
                miniNoticeRow(tag: "✦ 专业匹配", title: "创新实践学分申报", accent: false, added: false)
            }
            .opacity(sheetOpen ? 0.22 : 1.0)

            // Animated touch cursor landing directly on top-right ✨ icon
            if p > 0.14 && p < 0.42 {
                Circle()
                    .fill(.white.opacity(0.32))
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1.3) }
                    .frame(width: tapped ? 26 : 18, height: tapped ? 26 : 18)
                    .offset(x: 45, y: 2)
            }

            // Miniature 邮苑智脑 Sheet sliding up smoothly after tapping ✨
            if sheetOpen {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                        Text("邮苑智脑").font(.system(size: 12.5, weight: .bold))
                        Spacer()
                        Text("已滤无关").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(white: 0.08))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.white, in: Capsule())
                    }
                    .foregroundStyle(.white)

                    // Mini Ask Bar + Direct Answer
                    HStack(spacing: 5) {
                        Text("近期截止事项")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Image(systemName: "arrow.up")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color(white: 0.08))
                            .frame(width: 17, height: 17)
                            .background(.white, in: Circle())
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(.white.opacity(0.10), in: Capsule())

                    // Filtered Actionable DDL Card -> One-tap Task check
                    miniNoticeRow(tag: "今天截止", title: "创新学分材料提交", accent: true, added: added)
                    miniNoticeRow(tag: "3 天后", title: "本院开放日报名", accent: false, added: false)
                }
                .padding(11)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(white: 0.11))
                        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.9) }
                        .shadow(color: .black.opacity(0.6), radius: 18, y: 8)
                )
                .padding(.top, 38)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func miniNoticeRow(tag: String, title: String, accent: Bool, added: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(tag)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accent ? Color(white: 0.08) : .white.opacity(0.75))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(accent ? Color.white : Color.white.opacity(0.12), in: Capsule())
                Spacer()
                Text(added ? "已加待办 ✓" : "+ 待办")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(added ? Color(red: 0.44, green: 0.86, blue: 0.65) : .white.opacity(0.55))
            }
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
        }
        .padding(10)
        .background(.white.opacity(accent ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(added ? 0.45 : 0.10), lineWidth: 0.8)
        }
    }

    private func miniTimetableToCameraAnimation(p: Double) -> some View {
        let inCamera = p > 0.38 && p < 0.72
        let flash = p > 0.56 && p < 0.63
        let inAlbum = p >= 0.72
        return ZStack {
            // Timetable base
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("WEEK 17").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Text("五天课表").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
                HStack(spacing: 5) {
                    VStack(spacing: 18) {
                        ForEach(["08:00", "09:50", "13:00", "15:00"], id: \.self) { t in
                            Text(t).font(.system(size: 8.5, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5), spacing: 5) {
                        ForEach(0..<15, id: \.self) { idx in
                            let highlight = idx == 2
                            let filled = [0, 2, 4, 6, 8, 11, 13].contains(idx)
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(highlight ? Color.white : filled ? Color.white.opacity(0.14) : Color.white.opacity(0.03))
                                .frame(height: 44)
                                .overlay {
                                    if highlight {
                                        Text("通信\n305").font(.system(size: 8.5, weight: .bold)).foregroundStyle(Color(white: 0.08)).multilineTextAlignment(.center)
                                    }
                                }
                                .scaleEffect(highlight && p > 0.22 && p < 0.38 ? 0.92 : 1.0)
                        }
                    }
                }
            }
            .opacity(inCamera || inAlbum ? 0.12 : 1.0)

            // Camera shutter overlay
            if inCamera {
                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(white: 0.14))
                            .frame(height: 164)
                            .overlay {
                                // Chalkboard waveform sketch
                                Canvas { c, sz in
                                    var wave = Path()
                                    wave.move(to: CGPoint(x: 18, y: sz.height * 0.55))
                                    for x in stride(from: 18.0, to: sz.width - 18.0, by: 4) {
                                        let y = sz.height * 0.55 + sin(x * 0.09) * 26
                                        wave.addLine(to: CGPoint(x: x, y: y))
                                    }
                                    c.stroke(wave, with: .color(.white.opacity(0.75)), lineWidth: 1.6)
                                }
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color(red: 1.0, green: 0.85, blue: 0.35), lineWidth: 1.2)
                                    .frame(width: 48, height: 48)
                            }
                    }
                    Circle()
                        .fill(.white)
                        .frame(width: 44, height: 44)
                        .overlay { Circle().strokeBorder(Color(white: 0.08), lineWidth: 3).padding(3) }
                        .scaleEffect(flash ? 0.86 : 1.0)
                }
                .padding(10)
                .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }

            if flash {
                RoundedRectangle(cornerRadius: 20).fill(.white.opacity(0.85))
            }

            // Landed into dated notebook album
            if inAlbum {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("通信原理 · 课堂笔记").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        Spacer()
                        Text("12.26").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                    }
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { idx in
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(white: idx == 0 ? 0.24 : 0.14))
                                .frame(height: 68)
                                .overlay {
                                    Image(systemName: idx == 0 ? "waveform" : "doc.text.image")
                                        .foregroundStyle(.white.opacity(idx == 0 ? 0.92 : 0.45))
                                }
                                .overlay {
                                    if idx == 0 {
                                        RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.55), lineWidth: 1)
                                    }
                                }
                        }
                    }
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(red: 0.44, green: 0.86, blue: 0.65))
                        Text("已同步至系统相册").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.82))
                    }
                }
                .padding(13)
                .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.18), lineWidth: 0.8) }
            }
        }
    }

    private func miniLiquidTabAnimation(p: Double) -> some View {
        let idx = Int(p * 5) % 5
        let titles = ["今日邮苑", "33 频道", "五天课表", "课程笔记", "待办清单"]
        let icons = ["square.grid.2x2", "globe", "calendar", "book.pages", "checkmark.square"]
        return VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.16), lineWidth: 0.8) }
                VStack(spacing: 12) {
                    Image(systemName: icons[idx])
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(.white)
                    Text(titles[idx])
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(height: 220)
            .id(idx)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
            .animation(.spring(response: 0.38, dampingFraction: 0.84), value: idx)
        }
    }

    private func miniTabBar(activeIndex: Int) -> some View {
        let icons = ["square.grid.2x2", "globe", "calendar", "book.pages", "checkmark.square"]
        return GeometryReader { geo in
            let w = (geo.size.width - 8) / 5
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                    .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.6) }
                Capsule()
                    .fill(.white)
                    .frame(width: w, height: 32)
                    .offset(x: 4 + w * CGFloat(activeIndex))
                    .animation(.spring(response: 0.42, dampingFraction: 0.72), value: activeIndex)
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: icons[i])
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(i == activeIndex ? Color(white: 0.08) : .white.opacity(0.58))
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .frame(height: 40)
    }
}

// MARK: - Act 3 Brushed Machined Titanium Metallic Pass Card

private struct MachinedMetallicPassCard: View {
    @EnvironmentObject private var profile: UserProfileStore
    let college: Channel
    let lightMetal: Bool
    let gyroRoll: Double
    let gyroPitch: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let drift = sin(t * 0.95) * 0.28
            let hoverY = sin(t * 1.15) * 5.0
            let hoverX = cos(t * 0.85) * 3.5
            let sheenX = 0.5 + gyroRoll * 0.85 + drift
            let ink: Color = lightMetal ? Color(white: 0.08) : Color(white: 0.96)
            let sub: Color = lightMetal ? Color(white: 0.36) : Color.white.opacity(0.54)

            ZStack {
                // Machined 3D metallic edge thickness under-slab
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(lightMetal ? Color(white: 0.62) : Color(white: 0.04))
                    .offset(y: 4)

                // Base brushed machined titanium body
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        lightMetal
                        ? LinearGradient(colors: [Color(white: 0.96), Color(white: 0.82), Color(white: 0.91), Color(white: 0.76)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(white: 0.28), Color(white: 0.12), Color(white: 0.22), Color(white: 0.07)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
                    )

                // Fine anisotropic brushed titanium micro-grain lines + radial metallic lathe sheen
                Canvas { c, size in
                    let step: CGFloat = 2.4
                    for y in stride(from: 0.0, to: size.height, by: step) {
                        let op = (Int(y) % 5 == 0) ? 0.065 : 0.028
                        c.stroke(
                            Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) },
                            with: .color(lightMetal ? .black.opacity(op) : .white.opacity(op)),
                            lineWidth: 0.55
                        )
                    }
                    let center = CGPoint(x: size.width * sheenX, y: size.height * (0.38 + gyroPitch * 0.4))
                    let r = size.width * 0.68
                    c.fill(
                        Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                        with: .radialGradient(
                            Gradient(colors: [.white.opacity(lightMetal ? 0.65 : 0.30), .clear]),
                            center: center, startRadius: 4, endRadius: r
                        )
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                // Moving diagonal metallic specular light blade
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white.opacity(lightMetal ? 0.62 : 0.34), .clear],
                            startPoint: UnitPoint(x: sheenX - 0.50, y: 0),
                            endPoint: UnitPoint(x: sheenX + 0.30, y: 1)
                        )
                    )

                // CNC double-bevel rim glint
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(lightMetal ? 0.95 : 0.62), ink.opacity(0.14), .white.opacity(lightMetal ? 0.70 : 0.30)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.4
                    )

                // Clean Minimal Engraved Content (Zero Fluff)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        ProfileAvatarBadge(size: 48, onDark: !lightMetal)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.displayName)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(ink)
                            Text(profile.identityLine)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .tracking(0.8)
                                .foregroundStyle(sub)
                                .lineLimit(1)
                        }
                        Spacer()
                        ByraVectorMark()
                            .frame(width: 36, height: 36)
                            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(ink.opacity(0.22), lineWidth: 0.7) }
                    }

                    Spacer()

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(college.accountName)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("NO. BUPT-26  ·  TITANIUM")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .tracking(1.7)
                                .foregroundStyle(sub)
                        }
                        Spacer()
                        Image(systemName: college.icon)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(ink.opacity(0.78))
                    }
                }
                .padding(22)
            }
            .rotation3DEffect(.degrees(hoverY), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            .rotation3DEffect(.degrees(hoverX), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
            .shadow(color: .black.opacity(0.62), radius: 30, y: 18)
        }
    }
}

// MARK: - Living Silk Backdrop & Exact Byra Vector Emblem

private struct LiquidSilkFluidCanvas: View {
    let act: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let rect = CGRect(origin: .zero, size: size)
                ctx.fill(Path(rect), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.025, green: 0.032, blue: 0.052), Color(red: 0.055, green: 0.075, blue: 0.125), Color(red: 0.02, green: 0.025, blue: 0.04)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                ))

                let shift = Double(act) * 0.55
                for i in 0..<3 {
                    let phase = t * (0.34 + Double(i) * 0.11) + Double(i) * 2.1 + shift
                    var path = Path()
                    let yBase = size.height * (0.24 + Double(i) * 0.25)
                    path.move(to: CGPoint(x: -50, y: yBase + sin(phase) * 60))
                    path.addCurve(
                        to: CGPoint(x: size.width + 50, y: yBase + cos(phase * 0.8) * 65),
                        control1: CGPoint(x: size.width * 0.30, y: yBase - 120 * sin(phase * 0.9)),
                        control2: CGPoint(x: size.width * 0.70, y: yBase + 120 * cos(phase * 0.7))
                    )
                    let tint = i == 1
                        ? Color(red: 0.65, green: 0.80, blue: 1.0).opacity(0.15)
                        : Color.white.opacity(i == 0 ? 0.11 : 0.07)
                    ctx.stroke(
                        path,
                        with: .linearGradient(Gradient(colors: [.clear, tint, .clear]), startPoint: CGPoint(x: 0, y: yBase), endPoint: CGPoint(x: size.width, y: yBase)),
                        lineWidth: size.width * (0.28 - Double(i) * 0.05)
                    )
                }
            }
            .blur(radius: 30)
        }
    }
}

private struct ByraVectorMark: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 100.0
            let bgRect = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.width * 0.24)
            ctx.fill(bgRect, with: .linearGradient(
                Gradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.22), Color(red: 0.06, green: 0.07, blue: 0.09)]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)
            ))

            var upper = Path()
            upper.move(to: CGPoint(x: 35.25 * s, y: 20 * s))
            upper.addLine(to: CGPoint(x: 55.25 * s, y: 20 * s))
            upper.addArc(center: CGPoint(x: 55.25 * s, y: 36.5 * s), radius: 16.5 * s, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            upper.addLine(to: CGPoint(x: 35.25 * s, y: 53 * s))
            upper.closeSubpath()
            ctx.fill(upper, with: .color(.white.opacity(0.36)))

            var lower = Path()
            lower.move(to: CGPoint(x: 35.25 * s, y: 44 * s))
            lower.addLine(to: CGPoint(x: 57.75 * s, y: 44 * s))
            lower.addArc(center: CGPoint(x: 57.75 * s, y: 62 * s), radius: 18 * s, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            lower.addLine(to: CGPoint(x: 35.25 * s, y: 80 * s))
            lower.closeSubpath()
            ctx.fill(lower, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.95), Color(white: 0.68)]),
                startPoint: CGPoint(x: 36 * s, y: 44 * s),
                endPoint: CGPoint(x: 74 * s, y: 80 * s)
            ))

            let stem = Path(roundedRect: CGRect(x: 28.75 * s, y: 20 * s, width: 13 * s, height: 60 * s), cornerRadius: 6.5 * s)
            ctx.fill(stem, with: .linearGradient(
                Gradient(colors: [.white, Color(white: 0.85)]),
                startPoint: CGPoint(x: 29 * s, y: 20 * s),
                endPoint: CGPoint(x: 42 * s, y: 80 * s)
            ))
        }
    }
}
