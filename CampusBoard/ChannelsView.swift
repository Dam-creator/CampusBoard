import SwiftUI

struct ChannelsView:View {
    @EnvironmentObject private var store:FeedStore
    @EnvironmentObject private var prefs:ChannelPreferences
    @State private var query = ""
    @State private var selectedGroup: ChannelGroup?
    @State private var collapsed = Set<ChannelGroup>()
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:15) {
                    CampusHeader(title:"学院与频道",eyebrow:"COLLEGES & CHANNELS / \(store.channels.count) 频道") { EmptyView() }
                    CampusSearch(query:$query,prompt:"搜索学院、简称或拼音首字母")
                    ScrollView(.horizontal) {
                        HStack(spacing:6) {
                            Button { withAnimation(.snappy(duration:0.2)) { selectedGroup = nil } } label:{
                                CampusChip(text:"全部 \(store.channels.count)",active:selectedGroup == nil)
                            }
                            ForEach(ChannelGroup.allCases,id:\.self) { group in
                                let count = store.channels.filter { $0.group == group }.count
                                Button { withAnimation(.snappy(duration:0.2)) { selectedGroup = selectedGroup == group ? nil : group } } label:{
                                    CampusChip(text:"\(group.shortLabel) \(count)",active:selectedGroup == group)
                                }
                            }
                        }.buttonStyle(.plain)
                    }.scrollIndicators(.hidden)
                    let channels = store.channels.filter { $0.matches(query) && (selectedGroup == nil || $0.group == selectedGroup) }
                    let followed = channels.filter { prefs.followedAccounts.contains($0.id) }
                    if !followed.isEmpty {
                        Text("我的关注").font(.headline)
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(followed) { channel in
                                    NavigationLink { ChannelDetailView(channel:channel) } label:{
                                        Label(channel.shortName,systemImage:prefs.primaryCollege == channel.id ? "star.fill" : channel.icon).font(.subheadline.bold()).glassCard(14)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.scrollIndicators(.hidden)
                    }
                    if channels.isEmpty { ContentUnavailableView.search(text:query) }
                    ForEach(ChannelGroup.allCases,id:\.self) { group in
                        let subset = channels.filter { $0.group == group }
                        if !subset.isEmpty {
                            let expanded = !collapsed.contains(group) || !query.isEmpty || selectedGroup != nil
                            Button {
                                withAnimation { if !collapsed.insert(group).inserted { collapsed.remove(group) } }
                            } label:{
                                HStack {
                                    Text(group.rawValue).font(.headline)
                                    Text("\(subset.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName:expanded ? "chevron.up" : "chevron.down").font(.caption.bold())
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).disabled(!query.isEmpty || selectedGroup != nil)
                            if expanded {
                                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:11) {
                                    ForEach(subset) { channel in ChannelTile(channel:channel) }
                                }
                            }
                        }
                    }
                }.padding(.horizontal,16).padding(.top,10).padding(.bottom,22)
            }.scrollDismissesKeyboard(.interactively).background { CampusBackdrop() }.toolbar(.hidden,for:.navigationBar)
        }
    }
}

private struct ChannelTile:View {
    let channel:Channel
    @EnvironmentObject private var store:FeedStore
    @EnvironmentObject private var prefs:ChannelPreferences
    var body:some View {
        let entries = store.entries(for:channel)
        let following = prefs.followedAccounts.contains(channel.id)
        NavigationLink { ChannelDetailView(channel:channel) } label:{
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing: 6) {
                    Image(systemName:channel.icon).frame(width:30,height:30).background(.primary.opacity(0.07),in:Circle())
                    CampusChip(text:"\(entries.count)")
                }
                .padding(.trailing, 32)
                HStack(spacing:3) {
                    Text(channel.shortName).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength:0)
                    Text(entries.first?.stamp ?? "—").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(entries.first?.title ?? "暂无动态").font(.caption).lineLimit(2,reservesSpace:true).foregroundStyle(.secondary)
            }.glassCard(13)
        }.buttonStyle(.plain).overlay(alignment:.topTrailing) {
            Button { prefs.toggle(channel) } label:{
                Image(systemName:following ? "star.fill" : "star").frame(width:44,height:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(following ? "取消关注" : "关注")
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
