import Foundation
import Combine

/// No account, device identifier, content, or persistent installation ID.
struct ActivityPayload: Codable, Equatable {
    let day, daily, weekly, monthly, version: String

    static func make(at date: Date, version: String, previous: Self?) -> Self {
        let day = CampusTime.format(date, "yyyy-MM-dd")
        let week = CampusTime.calendar.dateInterval(of: .weekOfYear, for: date)
        let sameWeek = previous.flatMap { CampusTime.parse($0.day) }.map { week?.contains($0) == true } ?? false
        func nonce() -> String { UUID().uuidString.lowercased() }
        return Self(day: day, daily: previous.flatMap { $0.day == day ? $0.daily : nil } ?? nonce(),
                    weekly: previous.flatMap { sameWeek ? $0.weekly : nil } ?? nonce(),
                    monthly: previous.flatMap { $0.day.prefix(7) == day.prefix(7) ? $0.monthly : nil } ?? nonce(),
                    version: version)
    }
}

struct ActivityConfig: Decodable {
    let enabled: Bool
    let host: String?
    var destination: URL? {
        guard enabled, let host, host.count < 254,
              host.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$"#,
                         options: .regularExpression) != nil,
              !host.hasSuffix(".local"), !host.hasSuffix(".internal") else { return nil }
        return URL(string: "https://\(host)/v1/activity")
    }
}

@MainActor final class UsageSettings: ObservableObject {
    @Published private(set) var target: URL?
    @Published private(set) var allowedHost: String?
    @Published private(set) var available = false
    private let defaults: UserDefaults
    private let hostKey = "activity.chosenHost"
    private let previousKey = "activity.periods"
    private let dayKey = "activity.sent"
    private var request: Task<Void, Never>?
    private var lastCheck = Date.distantPast
    private var checking = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        allowedHost = defaults.string(forKey: hostKey)
    }

    func choose(_ value: Bool) {
        request?.cancel()
        request = nil
        defaults.removeObject(forKey: previousKey)
        defaults.removeObject(forKey: dayKey)
        allowedHost = value ? target?.host : nil
        defaults.set(allowedHost, forKey: hostKey)
        if value { sendIfNeeded() }
    }

    func foreground(force: Bool = false) async {
        guard !checking else { return }
        guard force || Date().timeIntervalSince(lastCheck) > 3600 else {
            sendIfNeeded()
            return
        }
        checking = true
        defer { checking = false }
        do {
            let url = URL(string: ByraRelease.base + "/usage.json")!
            let response = try await PublicHTTP.get(url, limit: 1024, timeout: 5)
            let config = try JSONDecoder().decode(ActivityConfig.self, from: response.data)
            target = config.destination
            available = true
            if allowedHost != nil && allowedHost != target?.host { choose(false) }
            lastCheck = .now
            sendIfNeeded()
        } catch {
            available = false
            target = nil
            lastCheck = Date().addingTimeInterval(-3300)
        }
    }

    private func sendIfNeeded() {
        guard request == nil, let target, let allowedHost, target.host == allowedHost,
              let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
        let previous = try? JSONDecoder().decode(ActivityPayload.self, from: defaults.data(forKey: previousKey) ?? Data())
        let event = ActivityPayload.make(at: .now, version: version, previous: previous)
        guard event.day != defaults.string(forKey: dayKey),
              let body = try? JSONEncoder().encode(event) else { return }
        defaults.set(body, forKey: previousKey)
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            guard !Task.isCancelled else { return }
            if (try? await PublicHTTP.submitActivity(body, to: target)) == true,
               !Task.isCancelled, self.allowedHost == allowedHost {
                defaults.set(event.day, forKey: dayKey)
            }
        }
    }
}
