import SwiftUI

struct ChannelsView: View {
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @State private var query = ""
    @State private var searching = false
    @State private var group: ChannelGroup? = .college
    private let shortcuts = [
        ("北京邮电大学", "官微", "building.columns.fill"), ("北邮微教务", "微教务", "calendar"),
        ("北京邮电大学图书馆", "图书馆", "book.closed"), ("北邮就业创业", "就业", "briefcase"),
        ("北邮研究生院", "研院", "graduationcap")
    ]

    private var primary: Channel { ChannelCatalog.channel(prefs.primaryCollege ?? "北邮信息与通信工程学院") }
    private var results: [Channel] {
        store.channels.filter { item in
            if !query.isEmpty { return item.matches(query) }
            if let group { return item.group == group && item.id != primary.id }
            return prefs.followedAccounts.contains(item.id)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    CampusHeader(title: "学院与官方", eyebrow: "\(store.channels.count) CHANNELS") {
                        Button {
                            withAnimation(.snappy) { searching.toggle(); query = "" }
                        } label: { CampusRoundIcon(icon: searching ? "xmark" : "magnifyingglass") }
                        .buttonStyle(.plain).accessibilityLabel(searching ? "关闭搜索" : "搜索频道")
                    }
                    if searching || !query.isEmpty {
                        CampusSearch(query: $query, prompt: "搜索全部频道、简称或拼音首字母")
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if query.isEmpty {
                        officialLinks
                        college
                        CampusUnderlineTabs(values: ChannelGroup.allCases.map(Optional.some) + [nil], selection: $group) {
                            $0?.shortLabel ?? "我的关注"
                        }
                    }
                    let items = results
                    if items.isEmpty {
                        if !query.isEmpty { ContentUnavailableView.search(text: query) }
                        else { ContentUnavailableView("还没有关注频道", systemImage: "star", description: Text("轻点频道右上角的星标即可关注。")) }
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible())], spacing: 11) {
                        ForEach(items) { channel in ChannelTile(channel: channel) }
                    }
                }.padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 26)
            }.scrollDismissesKeyboard(.interactively).campusRoot()
        }
    }

    private var officialLinks: some View {
        HStack(spacing: 0) {
            ForEach(shortcuts.indices, id: \.self) { index in
                let info = shortcuts[index]
                let channel = ChannelCatalog.channel(info.0)
                let recent = store.entries(for: channel).contains {
                    guard let date = $0.date else { return false }
                    return (-172800...0).contains(date.timeIntervalSinceNow)
                }
                if index > 0 { Spacer(minLength: 0) }
                NavigationLink { ChannelDetailView(channel: channel) } label: {
                    VStack(spacing: 7) {
                        Image(systemName: info.2).font(.system(size: 19, weight: .medium))
                            .frame(width: 50, height: 50).background { CampusGlass(radius: 16, raised: true) }
                            .overlay(alignment: .topTrailing) {
                                if recent { Circle().frame(width: 6.5, height: 6.5).padding(5) }
                            }
                        Text(info.1).font(.system(size: 12, weight: .semibold))
                    }.frame(minWidth: 56)
                }.buttonStyle(.plain).accessibilityLabel(info.1 + (recent ? "，近两天有更新" : ""))
            }
        }.padding(.horizontal, 3)
    }

    private var college: some View {
        let entries = store.entries(for: primary)
        let count = entries.filter { $0.date.map(CampusTime.calendar.isDateInToday) ?? false }.count
        return NavigationLink { ChannelDetailView(channel: primary) } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    CampusEyebrow(text: "MY COLLEGE · \(primary.shortName)")
                    Spacer()
                    HeroBadge(text: count > 0 ? "今日 +\(count)" : "\(entries.count) 篇")
                }
                Text(primary.accountName).font(.system(size: 18, weight: .bold))
                HStack {
                    Text("最新：\(entries.first?.title ?? "暂无动态")").lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                }.font(.footnote).foregroundStyle(.secondary)
            }.obsidian(18)
        }.buttonStyle(.plain).contextMenu {
            Menu("选择主学院") {
                ForEach(store.channels.filter { $0.group == .college }) { item in
                    Button(item.accountName) { if prefs.primaryCollege != item.id { prefs.choose(item) } }
                }
            }
            Button(prefs.followedAccounts.contains(primary.id) ? "取消关注" : "关注学院") { prefs.toggle(primary) }
        }
    }
}

private struct ChannelTile: View {
    let channel: Channel
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let entries = store.entries(for: channel)
        let today = entries.first?.date.map(CampusTime.calendar.isDateInToday) ?? false
        let following = prefs.followedAccounts.contains(channel.id)
        NavigationLink { ChannelDetailView(channel: channel) } label: {
            VStack(alignment: .leading, spacing: 8) {
                CampusChip(text: today ? "今日新发" : "\(entries.count) 篇", active: today, small: true)
                Text(channel.shortName).font(.system(size: 17, weight: .bold)).lineLimit(1)
                Text(entries.first?.title ?? "暂无动态").font(.footnote).lineLimit(2, reservesSpace: true).foregroundStyle(.secondary)
            }.glassCard(14)
        }.buttonStyle(.plain).overlay(alignment: .topTrailing) {
            Button { prefs.toggle(channel) } label: {
                Image(systemName: following ? "star.fill" : "star").font(.system(size: 14))
                    .foregroundStyle(following ? CampusPalette.ink(scheme) : CampusPalette.muted(scheme).opacity(0.6))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel((following ? "取消关注" : "关注") + channel.shortName)
        }
    }
}

struct ChannelDetailView:View {
    let channel:Channel
    @EnvironmentObject private var store:FeedStore
    @EnvironmentObject private var prefs:ChannelPreferences
    @State private var filters = FeedFilters()
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:14) {
                VStack(alignment:.leading,spacing:12) {
                    CampusEyebrow(text:"\(channel.group.rawValue)  /  \(store.entries(for:channel).count) 篇")
                    Label(channel.accountName,systemImage:channel.icon).font(.title3.bold())
                    HStack {
                        Button { prefs.toggle(channel) } label:{ CampusChip(text:prefs.followedAccounts.contains(channel.id) ? "取消关注" : "关注",active:true) }
                        if channel.group == .college {
                            Button { prefs.choose(channel) } label:{ CampusChip(text:prefs.primaryCollege == channel.id ? "★ 我的学院" : "设为我的学院") }
                        }
                    }.buttonStyle(.plain)
                }.glassCard()
                CampusSearch(query:$filters.query,prompt:"搜索本频道")
                FeedResults(filters:filters,channel:channel)
            }.padding(16)
        }.navigationTitle(channel.shortName).navigationBarTitleDisplayMode(.inline).background { CampusBackdrop() }
    }
}

