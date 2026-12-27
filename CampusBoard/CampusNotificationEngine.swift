import Foundation
import SwiftUI
import UserNotifications

/// Opt-in native notification engine for Byra Pulse:
/// 1) Strictly relevant upcoming DDLs (eve 20:00 + day-of 09:00)
/// 2) Fresh updates from user's college & followed channels
/// 3) Owner broadcasts published from Byra Control
@MainActor final class CampusNotificationEngine: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "byra.alerts.enabled")
            if !enabled { clearScheduledIntelNotifications() }
        }
    }
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var scheduledDDLCount = 0
    @Published var liveToast: ToastPayload?

    struct ToastPayload: Equatable, Identifiable {
        let id = UUID()
        let badge: String
        let title: String
        let body: String
    }

    private let center = UNUserNotificationCenter.current()
    private let seenFeedKey = "byra.alerts.seenFeedIDs"
    private let lastBroadcastKey = "byra.alerts.lastBroadcastID"
    private let seededKey = "byra.alerts.seeded"
    private let promptedKey = "byra.alerts.prompted.v1"
    private var toastDismissTask: Task<Void, Never>?

    var shouldPromptOptIn: Bool {
        !enabled && authorization == .notDetermined && !UserDefaults.standard.bool(forKey: promptedKey)
    }

    func markPromptHandled() {
        UserDefaults.standard.set(true, forKey: promptedKey)
    }

    override init() {
        enabled = UserDefaults.standard.bool(forKey: "byra.alerts.enabled")
        super.init()
        center.delegate = self
        Task { await refreshAuthorization() }
    }

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        authorization = settings.authorizationStatus
        if authorization == .denied, enabled {
            enabled = false
        }
    }

    /// Explicitly requests user permission only when user opts in.
    func setOptIn(_ wantOn: Bool) async -> Bool {
        if !wantOn {
            enabled = false
            clearScheduledIntelNotifications()
            return false
        }
        await refreshAuthorization()
        switch authorization {
        case .authorized, .provisional, .ephemeral:
            enabled = true
            return true
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                await refreshAuthorization()
                enabled = granted
                return granted
            } catch {
                enabled = false
                return false
            }
        case .denied:
            enabled = false
            return false
        @unknown default:
            enabled = false
            return false
        }
    }

    /// Synchronizes relevant-only DDL reminders and notifies newly arrived followed/college highlights.
    func syncIntelAlerts(deadlines: [CampusIntelFeed.DeadlineItem], alerts: [CampusIntelFeed.AlertCandidate]) {
        guard enabled, authorization == .authorized || authorization == .provisional else { return }
        scheduleRelevantDDLs(deadlines)
        deliverFreshFollowAlerts(alerts.filter { $0.kind == "followed" })
    }

    /// Fires a lively system popup notification + in-app toast when a brand-new Owner Broadcast arrives.
    func notifyBroadcastIfNeeded(_ notice: ServiceNoticePayload) {
        guard notice.active, !notice.id.isEmpty, !notice.title.isEmpty else { return }
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: lastBroadcastKey) != notice.id else { return }
        defaults.set(notice.id, forKey: lastBroadcastKey)

        let title = "📣 Byra 速报 · \(notice.title)"
        let body = notice.body.isEmpty ? "开发者刚发来一条最新通知，点开 Byra 看看吧 ✨" : notice.body

        guard enabled, authorization == .authorized || authorization == .provisional else { return }
        scheduleImmediate(id: "byra.broadcast.\(notice.id)", title: title, body: body, delay: 1.0)
        presentInAppToast(badge: "Byra 速报", title: notice.title, body: body)
    }

    /// Lets the user preview how lively Byra Pulse notifications look and sound immediately.
    func sendPreviewAlert(profileLabel: String, topDDL: CampusIntelFeed.DeadlineItem?) {
        let title: String
        let body: String
        if let ddl = topDDL {
            let short = String(ddl.title.prefix(22))
            title = ddl.days_left <= 1 ? "🔥 最后一天 · \(ddl.account)" : "⏳ \(ddl.days_left) 天后截止 · \(ddl.account)"
            body = (ddl.alert_copy?.isEmpty == false ? ddl.alert_copy! : nil)
                ?? "别让好机会溜走！《\(short)》快到截稿日了，趁现在 3 分钟搞定它 ✨"
        } else {
            title = "✦ 邮苑智脑已就绪"
            body = "已为你锁定「\(profileLabel)」，无关通知自动静音，重要截止准时敲你 ✨"
        }

        presentInAppToast(badge: "智脑提醒", title: title, body: body)
        if enabled, authorization == .authorized || authorization == .provisional {
            scheduleImmediate(id: "byra.preview.\(Int(Date().timeIntervalSince1970))", title: title, body: body, delay: 1.5)
        }
    }

    func presentInAppToast(badge: String, title: String, body: String) {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.46, dampingFraction: 0.80)) {
            liveToast = ToastPayload(badge: badge, title: title, body: body)
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(4.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { liveToast = nil }
        }
    }

    func dismissToast() {
        toastDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.22)) { liveToast = nil }
    }

    // MARK: - Private Scheduling

    private func scheduleRelevantDDLs(_ items: [CampusIntelFeed.DeadlineItem]) {
        let cal = CampusTime.calendar
        let now = Date()
        center.getPendingNotificationRequests { [weak self] existing in
            guard let self else { return }
            let stale = existing.map(\.identifier).filter { $0.hasPrefix("byra.ddl.") }
            if !stale.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: stale)
            }
            var scheduled = 0
            for item in items.prefix(8) where item.relevant != false && item.days_left >= 0 && item.days_left <= 14 {
                guard let dueDate = CampusTime.parse(item.deadline) else { continue }
                let shortTitle = String(item.title.prefix(24))
                let lively = (item.alert_copy?.isEmpty == false ? item.alert_copy! : nil)
                    ?? "盯紧时间！《\(shortTitle)》即将截止，打开 Byra 一键核对别错过 ✨"

                // 1) Eve reminder at 20:00 (1 day before deadline)
                if let eveDay = cal.date(byAdding: .day, value: -1, to: dueDate),
                   let fireEve = cal.date(bySettingHour: 20, minute: 0, second: 0, of: eveDay),
                   fireEve > now {
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireEve)
                    let content = UNMutableNotificationContent()
                    content.title = "⏳ 明天截止 · \(item.account)"
                    content.body = lively
                    content.sound = .default
                    let req = UNNotificationRequest(
                        identifier: "byra.ddl.eve.\(item.id)",
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    )
                    self.center.add(req)
                    scheduled += 1
                }

                // 2) Morning reminder at 09:00 on the day of deadline
                if let fireMorning = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dueDate),
                   fireMorning > now {
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireMorning)
                    let content = UNMutableNotificationContent()
                    content.title = "🔥 今天截稿 · \(item.account)"
                    content.body = "最后冲刺！《\(shortTitle)》今天截止，点开 Byra 确认提交，稳稳拿下 🎯"
                    content.sound = .default
                    let req = UNNotificationRequest(
                        identifier: "byra.ddl.day.\(item.id)",
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    )
                    self.center.add(req)
                    scheduled += 1
                }
            }
            Task { @MainActor in self.scheduledDDLCount = scheduled }
        }
    }

    private func deliverFreshFollowAlerts(_ items: [CampusIntelFeed.AlertCandidate]) {
        guard !items.isEmpty else { return }
        let defaults = UserDefaults.standard
        var seen = defaults.stringArray(forKey: seenFeedKey) ?? []
        let seenSet = Set(seen)

        // First run: quietly seed existing alerts so opting in never spams historical items.
        if !defaults.bool(forKey: seededKey) {
            defaults.set(true, forKey: seededKey)
            let seeded = Array((seen + items.map(\.id)).suffix(120))
            defaults.set(seeded, forKey: seenFeedKey)
            return
        }

        let fresh = items.filter { !seenSet.contains($0.id) }
        guard !fresh.isEmpty else { return }

        // Deliver at most 1 freshest highlight per refresh to stay respectful and lively.
        if let top = fresh.first {
            scheduleImmediate(id: "byra.feed.\(top.id)", title: top.title, body: top.body, delay: 1.5)
        }
        seen.append(contentsOf: fresh.map(\.id))
        defaults.set(Array(seen.suffix(120)), forKey: seenFeedKey)
    }

    private func scheduleImmediate(id: String, title: String, body: String, delay: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(0.5, delay), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private func clearScheduledIntelNotifications() {
        center.getPendingNotificationRequests { [weak self] reqs in
            let ids = reqs.map(\.identifier).filter { $0.hasPrefix("byra.ddl.") || $0.hasPrefix("byra.feed.") }
            if !ids.isEmpty { self?.center.removePendingNotificationRequests(withIdentifiers: ids) }
            Task { @MainActor in self?.scheduledDDLCount = 0 }
        }
    }

    // Show lively notifications even while Byra is open in the foreground
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}

/// Sleek floating monochrome glass notification preview toast (mirrors Dynamic Island drop-in)
struct LiveAlertToastBanner: View {
    let payload: CampusNotificationEngine.ToastPayload
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(payload.badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(white: 0.08))
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(.white, in: Capsule())
                    Text("刚刚")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.52))
                }
                Text(payload.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(payload.body)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.9) }
                .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
        )
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}

/// Active first-launch / upgrade smart notification value prompt sheet (explains concrete benefits before system permission popup).
struct SmartAlertPromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var alerts: CampusNotificationEngine
    let onEnabled: () -> Void
    let onLater: () -> Void
    @State private var requesting = false
    @State private var deniedHint = false

    private let benefits: [(icon: String, title: String, detail: String)] = [
        ("clock.badge.exclamationmark", "专属 DDL 准时叫醒", "自动筛除无关院系，只提醒你的紧迫截止"),
        ("sparkles", "本院与关注动态速达", "奖学金、竞赛报名与教务通知第一时间推送"),
        ("megaphone", "新版本与速报直达", "重要功能升级与校园服务公告不错过")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(CampusPalette.carbon)
                            .frame(width: 58, height: 58)
                            .overlay { Circle().strokeBorder(.white.opacity(0.24), lineWidth: 0.9) }
                            .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    Text("开启邮苑智脑提醒")
                        .font(.system(size: 21, weight: .bold))
                        .padding(.top, 4)
                    Text("不错过任何与你相关的北邮大事")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 6)

                VStack(spacing: 10) {
                    ForEach(benefits, id: \.title) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 36, height: 36)
                                .background(CampusPalette.tonal(scheme), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 14.5, weight: .bold))
                                Text(item.detail)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .glassCard(13)
                    }
                }

                if deniedHint {
                    Text("系统通知权限已关闭，可前往「设置 → Byra → 通知」开启")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 8) {
                    Button {
                        guard !requesting else { return }
                        requesting = true
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        Task {
                            let ok = await alerts.setOptIn(true)
                            alerts.markPromptHandled()
                            requesting = false
                            if ok {
                                onEnabled()
                                dismiss()
                            } else {
                                deniedHint = true
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if requesting { ProgressView().controlSize(.small).tint(CampusPalette.pillInk(scheme)) }
                            Text(requesting ? "正在请求权限…" : "立即开启智能提醒")
                                .font(.system(size: 15.5, weight: .bold))
                        }
                        .foregroundStyle(CampusPalette.pillInk(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(CampusPalette.pillFill(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        alerts.markPromptHandled()
                        onLater()
                        dismiss()
                    } label: {
                        Text("暂不开启")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .foregroundStyle(CampusPalette.ink(scheme), CampusPalette.muted(scheme))
            .background { CampusBackdrop() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(CampusPalette.ink(scheme))
    }
}
