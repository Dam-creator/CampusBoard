import SwiftUI

struct ReminderPolicy {
    static func shouldPresent(_ release: ByraRelease, defaults: UserDefaults, at time: Date) -> Bool {
        let key = "update.dismissed.\(release.version).\(release.buildVersion)"
        guard let last = defaults.object(forKey: key) as? Date else { return true }
        let elapsed = time.timeIntervalSince(last)
        return elapsed < 0 || elapsed >= 86_400
    }

    static func acknowledge(_ release: ByraRelease, defaults: UserDefaults, at time: Date) {
        defaults.set(time, forKey: "update.dismissed.\(release.version).\(release.buildVersion)")
    }
}

@MainActor final class ReleaseReminder: ObservableObject {
    @Published private(set) var latest: ByraRelease?
    @Published var presented = false
    @Published var unableToOpen = false
    private var checking = false
    private var nextCheck = Date.distantPast

    func foreground() async {
        guard !checking, Date() >= nextCheck, !presented, !unableToOpen,
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String else { return }
        checking = true
        defer { checking = false }
        do {
            latest = try await ByraRelease.check(version: version, build: build)
            try Task.checkCancellation()
            nextCheck = Date().addingTimeInterval(6 * 3600)
            if let latest {
                presented = ReminderPolicy.shouldPresent(latest, defaults: .standard, at: .now)
            }
        } catch {
            // Keep the feed usable even while the update service is unavailable.
            nextCheck = Date().addingTimeInterval(600)
        }
    }
}

struct ReleaseNotice: ViewModifier {
    @Environment(\.openURL) private var openURL
    @ObservedObject var reminder: ReleaseReminder

    private func summary(_ notes: String?) -> String {
        guard let notes, !notes.isEmpty else { return "此版本包含新功能与修复。" }
        guard notes.count > 120 else { return notes }
        let excerpt = notes.prefix(120)
        if let end = excerpt.lastIndex(where: { "。！？".contains($0) }) {
            return String(excerpt[...end])
        }
        return String(excerpt.prefix(upTo: excerpt.lastIndex(of: " ") ?? excerpt.endIndex)) + "…"
    }

    func body(content: Content) -> some View {
        content.alert("Byra 有新版本", isPresented: $reminder.presented, presenting: reminder.latest) { release in
            Button("用 SideStore 更新") {
                ReminderPolicy.acknowledge(release, defaults: .standard, at: .now)
                guard let url = release.installationURL else { reminder.unableToOpen = true; return }
                openURL(url) { accepted in
                    if !accepted { reminder.unableToOpen = true }
                }
            }
            Button("稍后提醒", role: .cancel) {
                ReminderPolicy.acknowledge(release, defaults: .standard, at: .now)
            }
        } message: { release in
            Text("v\(release.version) (\(release.buildVersion))\n" +
                 summary(release.localizedDescription) + "\n\n需已配置 SideStore 并连接 Wi-Fi。")
        }
        .alert("未能打开 SideStore", isPresented: $reminder.unableToOpen) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("在「今日」点云朵，选择「检查更新」可下载并校验 IPA。若已通过 Xcode 安装，请保留原 App。")
        }
    }
}

/// Lightweight remote service notice from Beijing server (hidden completely when active == false).
struct ServiceNoticePayload: Decodable, Equatable {
    let active: Bool
    let id: String
    let title: String
    let body: String
    let url: String?
}

@MainActor final class ServiceNoticeStore: ObservableObject {
    @Published private(set) var current: ServiceNoticePayload?
    private let defaults: UserDefaults
    private var nextCheck = Date.distantPast
    private var checking = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func foreground() async {
        guard !checking, Date() >= nextCheck else { return }
        checking = true
        defer { checking = false }
        do {
            let url = URL(string: ByraRelease.mirrorBase + "/api/notice.json")!
            let reply = try await PublicHTTP.get(url, limit: 4096, timeout: 5)
            let notice = try JSONDecoder().decode(ServiceNoticePayload.self, from: reply.data)
            nextCheck = Date().addingTimeInterval(1800)
            let dismissed = defaults.string(forKey: "serviceNotice.dismissedID")
            if notice.active, !notice.id.isEmpty, !notice.title.isEmpty, dismissed != notice.id {
                current = notice
            } else {
                current = nil
            }
        } catch {
            nextCheck = Date().addingTimeInterval(600)
        }
    }

    func dismiss() {
        if let id = current?.id, !id.isEmpty {
            defaults.set(id, forKey: "serviceNotice.dismissedID")
        }
        current = nil
    }
}
