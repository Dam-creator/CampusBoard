import SwiftUI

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
    @StateObject private var updates = ReleaseReminder()
    @StateObject private var notice = ServiceNoticeStore()
    @StateObject private var usage = UsageSettings()
    @StateObject private var feed = FeedStore()
    @StateObject private var channels = ChannelPreferences()
    @StateObject private var academics = AcademicsStore()
    @StateObject private var notebooks = CourseNotebookStore()
    @StateObject private var navigation = CampusNavigation()
    @StateObject private var tasks = TaskStore(defaults: demo ? UserDefaults(suiteName: "CampusBoard.Demo")! : .standard)
    private static let demo = ProcessInfo.processInfo.arguments.contains("-demo-academics")

    var body: some Scene {
        WindowGroup {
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
            .modifier(ReleaseNotice(reminder: updates))
            .environmentObject(feed).environmentObject(channels).environmentObject(academics)
            .environmentObject(notebooks).environmentObject(tasks).environmentObject(navigation)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(.primary)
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
                }
                checkServices()
                await feed.load()
            }
        }
    }

    private func checkServices() {
        guard !Self.demo else { return }
        Task { await updates.foreground() }
        Task { await notice.foreground() }
        Task { await usage.foreground() }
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
