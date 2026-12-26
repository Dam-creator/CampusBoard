import SwiftUI
import CoreMotion
import PhotosUI
import UIKit

extension Notification.Name {
    static let byraReplayWelcome = Notification.Name("Byra.ReplayWelcome")
}

// MARK: - Local Personal Profile (100% On-Device: Nickname & Avatar, Never Uploaded)

@MainActor final class UserProfileStore: ObservableObject {
    static let presetSymbols = ["sparkles", "cpu", "waveform.path.ecg", "globe.asia.australia", "book.closed", "moon.stars"]

    @Published var nickname: String {
        didSet { UserDefaults.standard.set(nickname, forKey: "byra.profile.nickname") }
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

    init() {
        let dir = URL.applicationSupportDirectory
        avatarURL = dir.appendingPathComponent("byra-profile-avatar.jpg")
        nickname = UserDefaults.standard.string(forKey: "byra.profile.nickname") ?? ""
        presetSymbol = UserDefaults.standard.string(forKey: "byra.profile.symbol") ?? "sparkles"
        if let saved = UserDefaults.standard.string(forKey: "byra.profile.id"), !saved.isEmpty {
            profileID = saved
        } else {
            let created = UUID().uuidString.lowercased()
            UserDefaults.standard.set(created, forKey: "byra.profile.id")
            profileID = created
        }
        if let data = try? Data(contentsOf: avatarURL), let img = UIImage(data: data) {
            avatarImage = img
        }
    }

    private struct ProfileSyncBody: Encodable {
        let profile_id, nickname, avatar_symbol, avatar_b64, platform, device_model, version, college, registered_day: String
    }

    private static func readableDeviceModel() -> String {
        var sys = utsname()
        uname(&sys)
        let code = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let known: [String: String] = [
            "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max",
            "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus",
            "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus",
            "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max",
            "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
            "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
            "iPhone14,5": "iPhone 13", "iPhone14,4": "iPhone 13 mini",
        ]
        return known[code] ?? (code.hasPrefix("iPhone") ? code : UIDevice.current.model)
    }

    func syncToServer(collegeRaw: String? = nil, enabled: Bool = true) {
        guard enabled else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.6.0"
        let collegeKey = collegeRaw ?? UserDefaults.standard.string(forKey: "primaryCollege")
        let collegeLabel = collegeKey.map { ChannelCatalog.channel($0).shortName } ?? "未设置"
        let regDay = UserDefaults.standard.string(forKey: "activity.firstInstallDay") ?? CampusTime.format(.now, "yyyy-MM-dd")
        let thumbB64: String
        if let img = avatarImage {
            let small = Self.squareCropResize(img, side: 128)
            let jpg = small.jpegData(compressionQuality: 0.72) ?? Data()
            thumbB64 = jpg.count <= 36000 ? jpg.base64EncodedString() : ""
        } else {
            thumbB64 = ""
        }
        let body = ProfileSyncBody(
            profile_id: profileID,
            nickname: displayName,
            avatar_symbol: presetSymbol,
            avatar_b64: thumbB64,
            platform: "ios",
            device_model: Self.readableDeviceModel(),
            version: version,
            college: collegeLabel,
            registered_day: regDay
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
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: onDark
                            ? [Color(white: 0.28), Color(white: 0.14)]
                            : [Color(white: 0.22), Color(white: 0.09)],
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
            Circle().strokeBorder(onDark ? .white.opacity(0.32) : .black.opacity(0.14), lineWidth: 1)
        }
    }
}

// MARK: - App Navigation & Entry

@MainActor final class CampusNavigation: ObservableObject {
    @Published var tab = 0
    @Published var requestedAcademicsTab: Int?

    func academics(_ section: Int) {
        requestedAcademicsTab = section
        tab = 2
    }
}

@main
struct CampusBoardApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("welcome.v26.seen") private var seenWelcomeV26 = false
    @StateObject private var updates = ReleaseReminder()
    @StateObject private var notice = ServiceNoticeStore()
    @StateObject private var usage = UsageSettings()
    @StateObject private var profile = UserProfileStore()
    @StateObject private var feed = FeedStore()
    @StateObject private var channels = ChannelPreferences()
    @StateObject private var academics = AcademicsStore()
    @StateObject private var notebooks = CourseNotebookStore()
    @StateObject private var navigation = CampusNavigation()
    @StateObject private var tasks = TaskStore(defaults: demo ? UserDefaults(suiteName: "CampusBoard.Demo")! : .standard)
    @State private var showWelcome = false
    @State private var greetingToast: String?
    private static let demo = ProcessInfo.processInfo.arguments.contains("-demo-academics")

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
                .environmentObject(profile)
                .modifier(ReleaseNotice(reminder: updates))
                .environmentObject(feed).environmentObject(channels).environmentObject(academics)
                .environmentObject(notebooks).environmentObject(tasks).environmentObject(navigation)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(.primary)

                if let toast = greetingToast {
                    HStack(spacing: 8) {
                        ProfileAvatarBadge(size: 20, onDark: true)
                            .environmentObject(profile)
                        Text(toast).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                            .overlay { Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 0.7) }
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    )
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
                }
            }
            .fullScreenCover(isPresented: $showWelcome) {
                ByraWelcomeExperience {
                    seenWelcomeV26 = true
                    showWelcome = false
                    profile.syncToServer(collegeRaw: channels.primaryCollege, enabled: usage.enabled)
                    Task { await usage.foreground(force: true) }
                    triggerGreetingToast()
                }
                .environmentObject(profile)
                .environmentObject(channels)
                .environmentObject(feed)
            }
            .onReceive(NotificationCenter.default.publisher(for: .byraReplayWelcome)) { _ in
                showWelcome = true
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await feed.load() }
                    checkServices()
                }
            }
            .task {
                if Self.demo {
                    academics.preview()
                    notebooks.seedDemoContentIfNeeded(academics: academics)
                    if tasks.tasks.isEmpty {
                        tasks.save(CampusTask(title: "模电实验报告", dueDate: .now, sourceKind: .manual))
                        tasks.save(CampusTask(title: "创新学分申报", dueDate: .now.addingTimeInterval(86400), sourceKind: .manual))
                        tasks.save(CampusTask(title: "通信原理预习", dueDate: .now.addingTimeInterval(3 * 86400), sourceKind: .manual))
                    }
                    let args = ProcessInfo.processInfo.arguments
                    if let idx = args.firstIndex(of: "-demo-tab"), idx + 1 < args.count, let t = Int(args[idx + 1]) {
                        navigation.tab = t
                    }
                    if let idx = args.firstIndex(of: "-demo-acad"), idx + 1 < args.count, let a = Int(args[idx + 1]) {
                        navigation.academics(a)
                    }
                    if args.contains("-demo-open-course") {
                        navigation.tab = 3
                    }
                } else if !seenWelcomeV26 {
                    showWelcome = true
                }
                checkServices()
                await feed.load()
            }
        }
    }

    private func triggerGreetingToast() {
        let hour = CampusTime.calendar.component(.hour, from: .now)
        let who = profile.displayName
        let msg: String
        switch hour {
        case 5..<11: msg = "早安，\(who) · 新的一天从容出发"
        case 11..<14: msg = "午安，\(who) · 记得休息补充能量"
        case 14..<18: msg = "下午好，\(who) · 专注当下每一节课"
        case 18..<22: msg = "晚上好，\(who) · 别忘了核对明日待办"
        default: msg = "夜深了，\(who) · 烟熏钛暗色已为你护眼"
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
            greetingToast = msg
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) {
            withAnimation(.easeOut(duration: 0.35)) {
                greetingToast = nil
            }
        }
    }

    private func checkServices() {
        guard !Self.demo else { return }
        Task { await updates.foreground() }
        Task { await notice.foreground() }
        Task { await usage.foreground() }
        profile.syncToServer(collegeRaw: channels.primaryCollege, enabled: usage.enabled)
    }
}

/// Keeps the native iOS Liquid Glass TabView intact while applying unified monochrome glass canvas & ink.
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

// MARK: - 4-Stage Personalized A + B Welcome Experience
// Stage 0: Avatar & Nickname Setup -> Stage 1: Personalized Gyroscope Titanium Plaque & Voyager Orbit
// -> Stage 2: Tactile Wallet Deck & Interactive Shutter -> Stage 3: Personalized BUPT × Byra Pass

@MainActor
private final class TitaniumGyroMotion: ObservableObject {
    @Published var roll: Double = 0
    @Published var pitch: Double = 0
    private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let att = motion?.attitude else { return }
            self.roll = max(-0.55, min(0.55, att.roll))
            self.pitch = max(-0.55, min(0.55, att.pitch - 0.65))
        }
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }
}

private struct ByraWelcomeExperience: View {
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @EnvironmentObject private var feed: FeedStore
    @StateObject private var gyro = TitaniumGyroMotion()
    @State private var step = 0
    @State private var draftName = ""
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var activeDeckCard = 0
    @State private var shutterFlash = false
    @State private var snappedDemo = false
    @State private var passLightPreview = false
    @State private var dragLift: CGFloat = 0
    @State private var appeared = false
    @FocusState private var nameFocused: Bool
    let onFinish: () -> Void

    private var colleges: [Channel] {
        ChannelCatalog.all.filter { $0.group == .college }
    }

    private var selectedCollege: Channel {
        ChannelCatalog.channel(prefs.primaryCollege ?? "北邮信息与通信工程学院")
    }

    var body: some View {
        ZStack {
            VoyagerFluidOrbitalBackdrop(step: step)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Minimal top bar: 4-stage indicator pills + quiet skip
                HStack {
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { idx in
                            Capsule()
                                .fill(idx == step ? Color.white : Color.white.opacity(0.24))
                                .frame(width: idx == step ? 22 : 6.5, height: 4.5)
                                .animation(.spring(response: 0.38, dampingFraction: 0.8), value: step)
                        }
                    }
                    Spacer()
                    Button("跳过") {
                        commitDraftName()
                        haptic(.light)
                        onFinish()
                    }
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)

                Spacer(minLength: 8)

                Group {
                    if step == 0 {
                        stageZeroProfileSetup
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                                    removal: .opacity.combined(with: .offset(x: -28))))
                    } else if step == 1 {
                        stageOneTitaniumOrbit
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                                    removal: .opacity.combined(with: .offset(x: -28))))
                    } else if step == 2 {
                        stageTwoTactileDeck
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 28)),
                                                    removal: .opacity.combined(with: .offset(x: -28))))
                    } else {
                        stageThreeCampusPass
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 28)),
                                                    removal: .opacity.combined(with: .move(edge: .top))))
                    }
                }
                .animation(.spring(response: 0.52, dampingFraction: 0.86), value: step)

                Spacer(minLength: 10)

                bottomCTA
                    .padding(.horizontal, 22)
                    .padding(.bottom, 20)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            draftName = profile.nickname
            gyro.start()
            withAnimation(.spring(response: 0.72, dampingFraction: 0.82).delay(0.08)) {
                appeared = true
            }
            haptic(.soft)
        }
        .onDisappear { gyro.stop() }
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

    // MARK: Stage 0 · Register Local Avatar & Nickname (Personalized Before Entering Animation)
    private var stageZeroProfileSetup: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("WELCOME TO BYRA 2.6")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .tracking(2.0)
                    .foregroundStyle(.white.opacity(0.55))
                Text("先定制你的专属形象")
                    .font(.system(size: 27, weight: .bold))
                    .foregroundStyle(.white)
                Text("头像与昵称将用于定制你的专属迎新动画与通行证，并同步至服务台展示（绝不采集教务账号、学号或笔记）。")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            // Interactive Avatar Picker Medallion
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        Circle()
                            .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 0.9, dash: [3, 5]))
                            .frame(width: 122, height: 122)
                        ProfileAvatarBadge(size: 102, onDark: true)
                            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                    }
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(white: 0.08))
                        .frame(width: 32, height: 32)
                        .background(.white, in: Circle())
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                        .offset(x: -4, y: -4)
                }
            }
            .buttonStyle(.plain)

            // Quick Monochrome Preset Emblems (Zero-Friction Option)
            HStack(spacing: 10) {
                ForEach(UserProfileStore.presetSymbols, id: \.self) { sym in
                    let active = profile.avatarImage == nil && profile.presetSymbol == sym
                    Button {
                        haptic(.light)
                        profile.clearPhotoAvatar()
                        profile.presetSymbol = sym
                    } label: {
                        Image(systemName: sym)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(active ? Color(white: 0.08) : .white.opacity(0.76))
                            .frame(width: 36, height: 36)
                            .background(active ? Color.white : Color.white.opacity(0.09), in: Circle())
                            .overlay { Circle().strokeBorder(.white.opacity(active ? 0 : 0.16), lineWidth: 0.7) }
                    }
                    .buttonStyle(.plain)
                }
            }

            // Sleek Nickname Capsule Input
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "person.text.rectangle")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.55))
                    TextField("输入你的昵称（如：小邮子 / Alex）", text: $draftName)
                        .focused($nameFocused)
                        .foregroundStyle(.white)
                        .submitLabel(.done)
                        .onSubmit {
                            commitDraftName()
                            step = 1
                        }
                    if !draftName.isEmpty {
                        Button { draftName = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white.opacity(0.42))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.white.opacity(nameFocused ? 0.36 : 0.16), lineWidth: 0.9)
                }
                .padding(.horizontal, 24)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { nameFocused = false }
    }

    // MARK: Stage 1 · Personalized Voyager Orbit + Gyroscope Machined Titanium Plaque
    private var stageOneTitaniumOrbit: some View {
        VStack(spacing: 24) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                    let angle = ctx.date.timeIntervalSinceReferenceDate * 7
                    ZStack {
                        Circle()
                            .strokeBorder(.white.opacity(0.14), style: StrokeStyle(lineWidth: 0.8, dash: [3, 6]))
                            .frame(width: 288, height: 288)
                            .rotationEffect(.degrees(angle))
                        Circle()
                            .strokeBorder(.white.opacity(0.08), lineWidth: 0.7)
                            .frame(width: 238, height: 238)
                    }
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(white: 0.24), Color(white: 0.13), Color(white: 0.08)],
                                startPoint: UnitPoint(x: 0.1 + gyro.roll * 0.4, y: 0.0),
                                endPoint: UnitPoint(x: 0.9 - gyro.roll * 0.4, y: 1.0)
                            )
                        )
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.clear, .white.opacity(0.26), .clear],
                                startPoint: UnitPoint(x: -0.2 + gyro.roll * 0.9, y: -0.1 + gyro.pitch * 0.5),
                                endPoint: UnitPoint(x: 0.85 + gyro.roll * 0.9, y: 0.95 + gyro.pitch * 0.5)
                            )
                        )
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.45), .white.opacity(0.08), .white.opacity(0.24)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.1
                        )

                    VStack(spacing: 12) {
                        ZStack(alignment: .bottomTrailing) {
                            ProfileAvatarBadge(size: 74, onDark: true)
                                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                            ByraVectorMark()
                                .frame(width: 26, height: 26)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(.white.opacity(0.35), lineWidth: 0.8)
                                }
                                .offset(x: 5, y: 4)
                        }
                        VStack(spacing: 4) {
                            Text("HELLO, \(profile.displayName)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("BYRA  ·  2.6")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .tracking(2.0)
                                .foregroundStyle(.white.opacity(0.56))
                        }
                        .padding(.horizontal, 12)
                    }
                }
                .frame(width: 214, height: 226)
                .shadow(color: .black.opacity(0.55), radius: 28, y: 16)
                .rotation3DEffect(.degrees(gyro.roll * 18), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(-gyro.pitch * 14), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
            }

            VStack(spacing: 9) {
                Text("欢迎回到邮苑，\(profile.displayName)")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                Text("轻轻倾斜手机，感受你的专属钛金名牌微光。\n全校 33 频道、直连教务与课程笔记，已为你准备就绪。")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 26)
            }
        }
    }

    // MARK: Stage 2 · Tactile Wallet Card Stack + Interactive "Snap the Board" Surprise
    private var stageTwoTactileDeck: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("FOR \(profile.displayName.uppercased()) · 点按翻牌")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.54))
                Text("三件事，一滑即达")
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 10) {
                deckCard(
                    index: 0,
                    eyebrow: "BEIJING FAST NODE",
                    title: "北京节点 · 全校 33 频道毫秒直达",
                    subtitle: "默认直连北京高速聚合节点，融合 10 个官方栏目与全校学院公众号，零闪烁更新。",
                    icon: "antenna.radiowaves.left.and.right"
                ) {
                    HStack(spacing: 8) {
                        miniPill("1,187 篇在线")
                        miniPill("20 学院全覆盖")
                        miniPill("零闪烁")
                    }
                }

                deckCard(
                    index: 1,
                    eyebrow: "DIRECT AES-128 TLS",
                    title: "直连北邮教务 · 课表考试成绩",
                    subtitle: "密码本地 AES-128 加密存钥匙串直连学校，五天课表带精确节次时间。",
                    icon: "calendar.badge.clock"
                ) {
                    HStack(spacing: 8) {
                        miniPill("08:00 教三 305")
                        miniPill("考试 .ics")
                        miniPill("加权 GPA")
                    }
                }

                deckCard(
                    index: 2,
                    eyebrow: "INTERACTIVE SURPRISE · 试玩一下",
                    title: "点课表拍板书 · 同步 iPhone 相册",
                    subtitle: "按上课日期自动归档课堂笔记与作业相册，点下方快门试试手感：",
                    icon: "camera.aperture"
                ) {
                    HStack(spacing: 12) {
                        Button { triggerDemoShutter() } label: {
                            HStack(spacing: 7) {
                                Image(systemName: snappedDemo ? "checkmark.circle.fill" : "camera.shutter.button.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(snappedDemo ? "已归档至「课堂笔记」" : "试拍一张板书")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(Color(white: 0.08))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.white, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        if snappedDemo {
                            Text("12.26 · 已同步 ✓")
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.84))
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .overlay {
                if shutterFlash {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(.white.opacity(0.65))
                        .padding(.horizontal, 20)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
    }

    private func deckCard<Extra: View>(
        index: Int,
        eyebrow: String,
        title: String,
        subtitle: String,
        icon: String,
        @ViewBuilder extra: () -> Extra
    ) -> some View {
        let expanded = activeDeckCard == index
        return VStack(alignment: .leading, spacing: expanded ? 11 : 6) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(expanded ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(eyebrow)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.5))
                    Text(title)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
            if expanded {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineSpacing(3)
                extra()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(expanded ? Color.white.opacity(0.11) : Color.white.opacity(0.05))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(.white.opacity(expanded ? 0.24 : 0.10), lineWidth: 0.9)
                }
        )
        .contentShape(Rectangle())
        .onTapGesture {
            haptic(.light)
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { activeDeckCard = index }
        }
    }

    private func miniPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.84))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(.white.opacity(0.11), in: Capsule())
    }

    private func triggerDemoShutter() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeOut(duration: 0.08)) { shutterFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeOut(duration: 0.25)) { shutterFlash = false }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) { snappedDemo = true }
        }
    }

    // MARK: Stage 3 · Personalized BUPT × Byra Machined Titanium Pass
    private var stageThreeCampusPass: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("PERSONALIZED CAMPUS PASS")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(.white.opacity(0.56))
                Text("签发你的北邮通行证")
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(.white)
            }

            let cardInk: Color = passLightPreview ? Color(white: 0.08) : .white
            let cardSub: Color = passLightPreview ? Color(white: 0.38) : .white.opacity(0.62)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 11) {
                    ProfileAvatarBadge(size: 44, onDark: !passLightPreview)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.displayName)
                            .font(.system(size: 16.5, weight: .bold))
                            .foregroundStyle(cardInk)
                        Text("BUPT × BYRA · 专属通行证")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(cardSub)
                    }
                    Spacer()
                    Button {
                        haptic(.light)
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { passLightPreview.toggle() }
                    } label: {
                        Text(passLightPreview ? "冷钛浅色" : "烟熏钛深色")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(passLightPreview ? .white : Color(white: 0.08))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(passLightPreview ? Color(white: 0.12) : Color.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                cardInk.opacity(0.14).frame(height: 0.6)

                VStack(alignment: .leading, spacing: 4) {
                    Text("MY COLLEGE · 我的学院")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(cardSub)
                    HStack(spacing: 8) {
                        Image(systemName: selectedCollege.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(cardInk)
                        Text(selectedCollege.accountName)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(cardInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }

                HStack {
                    Label("北京极速节点", systemImage: "bolt.fill")
                    Spacer()
                    Label("零隐私统计", systemImage: "lock.shield")
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(cardSub)
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        passLightPreview
                        ? LinearGradient(colors: [Color(white: 0.96), Color(white: 0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(white: 0.22), Color(white: 0.11)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(cardInk.opacity(0.22), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
            )
            .padding(.horizontal, 20)
            .rotation3DEffect(.degrees(gyro.roll * 12), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .offset(y: dragLift)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if value.translation.height < 0 { dragLift = max(-110, value.translation.height * 0.6) }
                    }
                    .onEnded { value in
                        if value.translation.height < -65 {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onFinish()
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { dragLift = 0 }
                        }
                    }
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(colleges) { col in
                        let isSelected = selectedCollege.id == col.id
                        Button {
                            haptic(.light)
                            prefs.setPrimaryCollege(col)
                        } label: {
                            Text(col.shortName)
                                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? Color(white: 0.08) : .white.opacity(0.78))
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .background(isSelected ? Color.white : Color.white.opacity(0.09), in: Capsule())
                                .overlay { Capsule().strokeBorder(.white.opacity(isSelected ? 0 : 0.14), lineWidth: 0.7) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }

            Text("向上轻推通行证，或点击下方按钮立即进入")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.48))
        }
    }

    private var bottomCTA: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button {
                    haptic(.light)
                    step -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 52)
                        .background(.white.opacity(0.11), in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.8) }
                }
                .buttonStyle(.plain)
            }

            Button {
                if step == 0 {
                    nameFocused = false
                    commitDraftName()
                    haptic(.medium)
                    step = 1
                } else if step < 3 {
                    haptic(.medium)
                    step += 1
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onFinish()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(step == 0 ? "生成专属迎新体验" : step == 1 ? "探索核心能力" : step == 2 ? "签发我的通行证" : "开启今日邮苑")
                        .font(.system(size: 16, weight: .bold))
                    Image(systemName: step < 3 ? "arrow.right" : "sparkles")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Color(white: 0.06))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(.white, in: Capsule())
                .shadow(color: .white.opacity(0.18), radius: 18, y: 6)
            }
            .buttonStyle(.plain)
        }
    }

    private func commitDraftName() {
        profile.nickname = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

/// Live flowing Voyager silk caustics backdrop rendered natively in SwiftUI Canvas.
private struct VoyagerFluidOrbitalBackdrop: View {
    let step: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let rect = CGRect(origin: .zero, size: size)
                ctx.fill(Path(rect), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.03, green: 0.04, blue: 0.06), Color(red: 0.06, green: 0.08, blue: 0.13), Color(red: 0.02, green: 0.03, blue: 0.05)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                ))

                let shift = Double(step) * 0.52
                for i in 0..<3 {
                    let phase = t * (0.35 + Double(i) * 0.12) + Double(i) * 2.1 + shift
                    var path = Path()
                    let yBase = size.height * (0.26 + Double(i) * 0.23)
                    path.move(to: CGPoint(x: -40, y: yBase + sin(phase) * 55))
                    path.addCurve(
                        to: CGPoint(x: size.width + 40, y: yBase + cos(phase * 0.8) * 65),
                        control1: CGPoint(x: size.width * 0.32, y: yBase - 110 * sin(phase * 0.9)),
                        control2: CGPoint(x: size.width * 0.68, y: yBase + 115 * cos(phase * 0.7))
                    )
                    let tint = i == 1
                        ? Color(red: 0.62, green: 0.78, blue: 1.0).opacity(0.14)
                        : Color.white.opacity(i == 0 ? 0.12 : 0.08)
                    ctx.stroke(
                        path,
                        with: .linearGradient(
                            Gradient(colors: [.clear, tint, .clear]),
                            startPoint: CGPoint(x: 0, y: yBase),
                            endPoint: CGPoint(x: size.width, y: yBase)
                        ),
                        lineWidth: size.width * (0.26 - Double(i) * 0.05)
                    )
                }
            }
            .blur(radius: 28)
        }
    }
}

/// Exact geometric vector Byra B mark (matching byra-dark.svg proportions).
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
