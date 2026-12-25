import SwiftUI

@main
struct CampusBoardApp: App {
    @StateObject private var feed = FeedStore()
    @StateObject private var channels = ChannelPreferences()
    @StateObject private var academics = AcademicsStore()
    @StateObject private var tasks = TaskStore()
    @State private var tab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection:$tab) {
                FeedView { tab = 1 }.tabItem { Label("信息台",systemImage:"newspaper") }.tag(0)
                ChannelsView().tabItem { Label("频道",systemImage:"square.grid.2x2") }.tag(1)
                AcademicsView().tabItem { Label("教务",systemImage:"graduationcap") }.tag(2)
                ChecklistView().tabItem { Label("待办",systemImage:"checklist") }.tag(3)
            }
            .environmentObject(feed).environmentObject(channels).environmentObject(academics).environmentObject(tasks)
            .environment(\.locale,Locale(identifier:"zh_CN"))
            .tint(.primary)
            .task { await feed.load() }
        }
    }
}
