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
    @StateObject private var feed = FeedStore()
    @StateObject private var channels = ChannelPreferences()
    @StateObject private var academics = AcademicsStore()
    @StateObject private var navigation = CampusNavigation()
    @StateObject private var tasks = TaskStore(defaults: demo ? UserDefaults(suiteName: "CampusBoard.Demo")! : .standard)
    private static let demo = ProcessInfo.processInfo.arguments.contains("-demo-academics")

    var body: some Scene {
        WindowGroup {
            TabView(selection: $navigation.tab) {
                FeedView().tag(0).toolbar(.hidden, for: .tabBar)
                ChannelsView().tag(1).toolbar(.hidden, for: .tabBar)
                AcademicsView(requestedTab: $navigation.requestedAcademicsTab).tag(2).toolbar(.hidden, for: .tabBar)
                ChecklistView().tag(3).toolbar(.hidden, for: .tabBar)
            }
            .environmentObject(feed).environmentObject(channels).environmentObject(academics)
            .environmentObject(tasks).environmentObject(navigation)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(.primary)
            .task {
                if Self.demo {
                    academics.preview()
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
                }
                await feed.load()
            }
        }
    }
}

// Keep the bar on the root side of each NavigationStack so pushed articles own their bottom inset.
private struct CampusRoot: ViewModifier {
    @EnvironmentObject private var nav: CampusNavigation
    @Environment(\.colorScheme) private var scheme
    private let items = [("今日", "square.grid.2x2"), ("频道", "globe"), ("教务", "calendar"), ("待办", "checkmark.square")]

    func body(content: Content) -> some View {
        content.background { CampusBackdrop() }
            .overlay(alignment: .bottom) {
                HStack(spacing: 0) {
                    ForEach(items.indices, id: \.self) { index in
                        let selected = index == nav.tab
                        Button { nav.tab = index } label: {
                            VStack(spacing: 3) {
                                Image(systemName: items[index].1).font(.system(size: 17, weight: .medium))
                                Text(items[index].0).font(.system(size: 10, weight: selected ? .bold : .medium))
                            }
                            .foregroundStyle(selected ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(CampusPalette.ink(scheme).opacity(selected ? (scheme == .dark ? 0.11 : 0.065) : 0), in: Capsule())
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(4).frame(height: 56)
                .background { CampusGlass(radius: 28, floating: true) }
                .padding(.horizontal, 14).padding(.bottom, 5)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .toolbar(.hidden, for: .navigationBar, .tabBar)
    }
}

extension View {
    func campusRoot() -> some View { modifier(CampusRoot()) }
}
