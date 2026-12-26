import SwiftUI

private extension FeedStore {
    // FeedStore.channels uses ChannelCatalog.all until the first snapshot arrives.
    var colleges: [Channel] { channels.filter { $0.group == .college } }
}

struct ChannelsView: View {
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var searching = false
    @State private var showsCollegePicker = false
    @State private var group: ChannelGroup? = .college
    private let shortcuts = [
        ("北京邮电大学", "校讯", "building.columns.fill"), ("北邮微教务", "微教务", "calendar"),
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
                    CampusHeader(title: "学院与官方") {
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
            .sheet(isPresented: $showsCollegePicker) { PrimaryCollegePickerSheet() }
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
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("我的学院")
                    .font(.system(size: 13, weight: .semibold))
                    .opacity(0.72)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HeroBadge(text: count > 0 ? "今日 +\(count)" : "\(entries.count) 篇").fixedSize()
                Button { showsCollegePicker = true } label: {
                    HStack(spacing: 5) {
                        Text(prefs.hasExplicitPrimaryCollege ? "切换学院" : "设置学院")
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CampusPalette.heroInk(scheme))
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .background(.white.opacity(0.21), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.38), lineWidth: 0.8) }
                    .frame(minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).fixedSize()
                .accessibilityLabel(prefs.hasExplicitPrimaryCollege ? "切换学院" : "设置我的学院")
            }
            NavigationLink { ChannelDetailView(channel: primary) } label: {
                HStack(spacing: 8) {
                    Text(primary.accountName)
                        .font(.system(size: 20, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.76)
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.obsidian(18).contextMenu {
            Menu("选择主学院") {
                ForEach(store.colleges) { item in
                    Button(item.accountName) { prefs.setPrimaryCollege(item) }
                }
            }
            Button(prefs.followedAccounts.contains(primary.id) ? "取消关注" : "关注学院") { prefs.toggle(primary) }
        }
    }
}

private struct PrimaryCollegePickerSheet: View {
    @EnvironmentObject private var store: FeedStore
    @EnvironmentObject private var prefs: ChannelPreferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var search = ""

    private var results: [Channel] {
        let query = search.lowercased().filter { !$0.isWhitespace }
        return store.colleges.filter { channel in
            if channel.matches(search) { return true }
            // Channel.matches includes initials. Also accept full pinyin with or without spaces.
            guard query.count >= 3, query.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
            let names = "\(channel.accountName) \(channel.shortName) \(channel.aliases)"
            let pinyin = names.applyingTransform(.mandarinToLatin, reverse: false)?
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .filter { !$0.isWhitespace }
            return pinyin?.contains(query) == true
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                CampusSearch(query: $search, prompt: "搜索学院名称、简称或拼音")
                    .padding(.horizontal, 16).padding(.vertical, 10)
                ScrollView {
                    let items = results
                    if items.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(items) { channel in
                                if channel.id != items.first?.id { CampusHairline().padding(.leading, 64) }
                                collegeRow(channel)
                            }
                        }.glassCard(0).padding(.horizontal, 16).padding(.vertical, 6)
                    }
                }.scrollDismissesKeyboard(.interactively)
            }
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
            .navigationTitle("选择我的学院")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }.tint(CampusPalette.ink(scheme))
    }

    private func collegeRow(_ channel: Channel) -> some View {
        let entries = store.entries(for: channel)
        let selected = prefs.primaryCollege == channel.id
        return Button {
            prefs.setPrimaryCollege(channel)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: channel.icon)
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 38, height: 38)
                    .background { CampusGlass(radius: 19, raised: true).clipShape(Circle()) }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(channel.accountName).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text("\(channel.shortName) · \(entries.count) 篇")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text(entries.first?.title ?? "暂无动态")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark.circle.fill").font(.title3).accessibilityHidden(true)
                }
            }.padding(14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
    @State private var showServices = false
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
                if store.entries(for: channel).isEmpty {
                    ContentUnavailableView {
                        Label("该频道近期暂无公开动态", systemImage: "text.bubble")
                    } description: {
                        Text(store.selected.isDefault && !store.supplement
                             ? "当前为官网直连模式，切换到「北京全校极速聚合」或开启公众号补充源即可同步全校学院动态。"
                             : "近期暂未抓取到该频道的新文章，可尝试刷新同步或向开发者反馈补充。")
                    } actions: {
                        Button("切换数据源 / 反馈") { showServices = true }
                    }
                    .sheet(isPresented: $showServices) { FeedSourcesView() }
                } else {
                    CampusSearch(query:$filters.query,prompt:"搜索本频道")
                    FeedResults(filters:filters,channel:channel)
                }
            }.padding(16)
        }.navigationTitle(channel.shortName).navigationBarTitleDisplayMode(.inline).background { CampusBackdrop() }
    }
}

