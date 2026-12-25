import SwiftUI

struct FeedView:View {
    @EnvironmentObject private var store:FeedStore
    @EnvironmentObject private var prefs:ChannelPreferences
    @State private var filters = FeedFilters()
    @State private var sources = false
    @State private var options = false
    let openChannels:()->Void

    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:13) {
                    CampusHeader(title:"校园信息台",eyebrow:"BUPT · FEED / " + CampusTime.format(.now,"M月d日 EEE")) {
                        Button { sources = true } label:{ CampusRoundIcon(icon:store.message == nil ? "icloud" : "exclamationmark.icloud") }.accessibilityLabel("数据源管理")
                        Button(action:openChannels) { CampusRoundIcon(icon:"square.grid.2x2") }.accessibilityLabel("关注频道")
                    }.buttonStyle(.plain)
                    HStack {
                        CampusSearch(query:$filters.query,prompt:"搜索资讯、学院与正文")
                        Button { options = true } label:{
                            CampusRoundIcon(icon: filters.period != .any || filters.source != nil || filters.group != nil || !filters.newestFirst ? "line.3.horizontal.decrease.circle.fill" : "slider.horizontal.3")
                        }.buttonStyle(.plain).accessibilityLabel("筛选与排序")
                    }
                    CampusSegmentedBar(values:FeedTopic.allCases,selection:$filters.topic) { $0.rawValue }
                    ScrollView(.horizontal) {
                        HStack(spacing:6) {
                            Button { filters.following = false; filters.source = nil; filters.group = nil } label:{ CampusChip(text:"全部频道",active:!filters.following && filters.source == nil && filters.group == nil) }
                            if let primary = prefs.primaryCollege.map(ChannelCatalog.channel) {
                                Button {
                                    if filters.source == primary.id { filters.source = nil }
                                    else { filters.following = false; filters.group = nil; filters.source = primary.id }
                                } label:{ CampusChip(text:"★ \(primary.shortName)",active:filters.source == primary.id) }
                            }
                            Button { filters.following = true; filters.source = nil; filters.group = nil } label:{ CampusChip(text:"我的关注 \(prefs.followedAccounts.count)",active:filters.following) }
                            ForEach([CreditTag.innovation,.labor],id:\.self) { credit in
                                Button { filters.credit = filters.credit == credit ? .all : credit } label:{ CampusChip(text:credit.rawValue,active:filters.credit == credit) }
                            }
                        }.buttonStyle(.plain)
                    }.scrollIndicators(.hidden)
                    if let message = store.message { Button(message) { sources = true }.font(.footnote) }
                    FeedResults(filters:filters,channel:nil)
                }.padding(.horizontal,16).padding(.top,10).padding(.bottom,22)
            }.background { CampusBackdrop() }.scrollDismissesKeyboard(.interactively)
            .refreshable { await store.refresh() }
            .toolbar(.hidden,for:.navigationBar)
            .sheet(isPresented:$sources) { FeedSourcesView() }
            .sheet(isPresented:$options) {
                NavigationStack {
                    Form {
                        Picker("时间",selection:$filters.period) { ForEach(FeedPeriod.allCases) { Text($0.rawValue).tag($0) } }
                        Picker("学分与学时",selection:$filters.credit) { ForEach(CreditTag.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
                        Picker("分组",selection:$filters.group) {
                            Text("全部").tag(ChannelGroup?.none)
                            ForEach(ChannelGroup.allCases,id:\.self) { Text($0.rawValue).tag(Optional($0)) }
                        }.onChange(of:filters.group) { filters.source = nil }
                        Picker("公众号",selection:$filters.source) {
                            Text("全部").tag(String?.none)
                            ForEach(store.channels.filter { filters.group == nil || filters.group == $0.group }) { Text($0.accountName).tag(Optional($0.id)) }
                        }
                        Picker("排序",selection:$filters.newestFirst) { Text("最新优先").tag(true); Text("最早优先").tag(false) }
                    }.navigationTitle("筛选与排序").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement:.cancellationAction) { Button("重置") { filters = FeedFilters() } }
                        ToolbarItem(placement:.confirmationAction) { Button("完成") { options = false } }
                    }
                }.presentationDetents([.medium,.large])
            }
        }
    }
}

struct FeedResults:View {
    @EnvironmentObject private var store:FeedStore
    @EnvironmentObject private var prefs:ChannelPreferences
    let filters:FeedFilters
    let channel:Channel?
    @State private var visible:[FeedEntry] = []
    @State private var focus:FeedEntry?
    @State private var revision = -1

    private struct Request:Equatable {
        let revision:Int
        let filters:FeedFilters
        let followed:Set<String>
    }
    var body:some View {
        let request = Request(revision:store.revision,filters:filters,followed:prefs.followedAccounts)
        LazyVStack(alignment:.leading,spacing:13) {
            if revision != store.revision || (store.isLoading && store.entries.isEmpty) {
                ProgressView().frame(maxWidth:.infinity).padding()
            } else if visible.isEmpty && focus == nil {
                ContentUnavailableView("暂无资讯",systemImage:"newspaper",description:Text(filters.following && prefs.followedAccounts.isEmpty ? "先到频道页关注感兴趣的公众号。" : "试试其他关键词或筛选条件。"))
            } else {
                if let focus {
                    NavigationLink { FeedDetailView(entry:focus) } label:{
                        VStack(alignment:.leading,spacing:14) {
                            HStack { CampusEyebrow(text:"焦点资讯 / " + focus.channel.shortName); Spacer(); Image(systemName:"arrow.up.right") }
                            Text(focus.title).font(.title3.bold()).lineSpacing(4).lineLimit(4).fixedSize(horizontal:false,vertical:true)
                            if let event = focus.events.first {
                                EventLabels(event:event)
                            } else {
                                HStack {
                                    Text(focus.date.map { CampusTime.format($0,"M月d日") } ?? "")
                                    Spacer()
                                    Text(focus.credits.first?.rawValue ?? focus.topic?.rawValue ?? "校园动态")
                                }.font(.caption.monospacedDigit()).opacity(0.78)
                            }
                        }.obsidian()
                    }.buttonStyle(.plain)
                }
                HStack {
                    CampusEyebrow(text:channel == nil ? "校园动态 / UPDATES" : "全部资讯")
                    Spacer()
                    Text("\(visible.count) 条").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(.horizontal,4)
                ForEach(visible) { entry in
                    NavigationLink { FeedDetailView(entry:entry) } label:{ FeedRow(entry:entry) }.buttonStyle(.plain)
                }
            }
        }.task(id:request) {
            if !filters.query.isEmpty { try? await Task.sleep(for:.milliseconds(150)) }
            guard !Task.isCancelled else { return }
            let input = channel.map { store.entries(for:$0) } ?? store.entries
            var result = await Task.detached(priority:.userInitiated) {
                request.filters.apply(input,followed:request.followed)
            }.value
            guard !Task.isCancelled else { return }
            if channel == nil, filters.newestFirst, filters.query.isEmpty, !result.isEmpty {
                let index = result.prefix(8).firstIndex { !$0.events.isEmpty || !$0.credits.isEmpty || $0.topics.contains(.notice) || $0.channel.group == .official } ?? 0
                focus = result.remove(at:index)
            } else { focus = nil }
            visible = result; revision = request.revision
        }
    }
}

struct FeedRow:View {
    let entry:FeedEntry
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:7) {
                Image(systemName:entry.topic?.icon ?? entry.channel.icon).font(.subheadline).frame(width:29,height:29).background(.primary.opacity(0.075),in:Circle())
                Text(entry.channel.shortName).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let tag = entry.credits.first?.rawValue ?? entry.topic?.rawValue { CampusChip(text:tag) }
                Spacer()
                Text(entry.stamp).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            Text(entry.title).font(.headline).lineLimit(3).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            if !entry.summary.isEmpty { Text(entry.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).lineSpacing(2) }
        }.glassCard()
    }
}
