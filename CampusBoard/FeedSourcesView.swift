import SwiftUI

struct FeedSourcesView:View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store:FeedStore
    @State private var edit:FeedSource?
    @State private var results = [UUID:String]()
    var body:some View {
        NavigationStack {
            List {
                Section("同步状态") {
                    Text(store.displayed?.name ?? store.selected.name)
                    if store.isLoading { ProgressView() }
                    if let message = store.message { Text(message) }
                    if let date = store.lastSync,date != .distantPast { Text("上次同步  " + CampusTime.format(date,"MM-dd HH:mm:ss")) }
                    Button("立即同步") { Task { await store.refresh() } }.disabled(store.isLoading)
                }
                Section("资讯源") {
                    ForEach(store.sources) { source in
                        VStack(alignment:.leading,spacing:10) {
                            Button { Task { await store.select(source) } } label:{
                                Label(source.name,systemImage:store.selected.id == source.id ? "checkmark.circle.fill" : "circle")
                            }
                            Text(source.url.absoluteString).font(.caption.monospaced()).foregroundStyle(.secondary)
                            HStack {
                                Button("连通性测试") {
                                    results[source.id] = "测试中…"
                                    Task { results[source.id] = await FeedStore.test(source.url) }
                                }
                                Spacer()
                                if !source.isDefault {
                                    Button("编辑") { edit = source }
                                    Button("删除",role:.destructive) { Task { await store.delete(source) } }
                                }
                            }.font(.subheadline)
                            if let result = results[source.id] { Text(result).font(.caption.monospacedDigit()) }
                        }.buttonStyle(.borderless)
                    }
                    Button("新增 JSON 源",systemImage:"plus") { edit = FeedSource(name:"",url:FeedSource.builtin.url) }
                }
            }.navigationTitle("数据源管理").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
            .sheet(item:$edit) { source in
                SourceEditor(source:source) { updated in
                    edit = nil; results[updated.id] = nil
                    Task { await store.save(updated) }
                }
            }
        }
    }
}

private struct SourceEditor:View {
    @State var source:FeedSource
    let save:(FeedSource)->Void
    @State private var address = ""
    @State private var result = ""
    var body:some View {
        NavigationStack {
            Form {
                TextField("名称",text:$source.name)
                TextField("https://…/articles.json",text:$address).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                if let url = secureLink(address) {
                    Button("连通性测试") { Task { result = await FeedStore.test(url) } }
                    Text(result)
                    Button("保存并切换") { source.url = url; save(source) }.disabled(source.name.trimmingCharacters(in:.whitespaces).isEmpty)
                } else { Text("请输入可公开读取的 HTTPS JSON 地址。").font(.footnote) }
            }.navigationTitle("自定义数据源")
            .onAppear { if !source.name.isEmpty { address = source.url.absoluteString } }
        }
    }
}
