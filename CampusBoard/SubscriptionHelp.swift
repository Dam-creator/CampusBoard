import SwiftUI

struct SubscriptionHelp: View {
    @Environment(\.dismiss) private var dismiss
    private let homepage = URL(string: "https://bupt-board.pages.dev/")!

    var body: some View {
        NavigationStack {
            List {
                Text("在 Safari 打开北邮信息差，轻点「分享」→「添加到主屏幕」。从新图标打开后，在站内点「开启通知」并选择订阅内容。")
                ShareLink(item: homepage) { Label("分享或复制网址", systemImage: "square.and.arrow.up") }
                Link(destination: homepage) { Label("打开北邮信息差", systemImage: "safari") }
            }
            .scrollContentBackground(.hidden)
            .background { CampusBackdrop() }
            .navigationTitle("订阅与推送")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
