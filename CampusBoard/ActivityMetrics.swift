import Foundation
import Combine

/// Validates a public HTTPS host: either a public DNS name or a public IPv4 address.
/// Strictly rejects loopback, link-local, RFC1918 private, CGNAT, multicast, and reserved ranges.
func isValidPublicHTTPSHost(_ host: String) -> Bool {
    guard !host.isEmpty, host.count < 254 else { return false }
    if host.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$"#,
                  options: .regularExpression) != nil {
        return !host.hasSuffix(".local") && !host.hasSuffix(".internal") && !host.hasSuffix(".localhost")
    }
    let parts = host.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else { return false }
    var octets: [Int] = []
    for p in parts {
        guard !p.isEmpty, p.count <= 3, p.allSatisfy(\.isASCII), p.allSatisfy(\.isNumber),
              !(p.count > 1 && p.first == "0"),
              let v = Int(p), (0...255).contains(v) else { return false }
        octets.append(v)
    }
    let (a, b) = (octets[0], octets[1])
    if a == 0 || a == 10 || a == 127 || a >= 224 { return false }
    if a == 100 && (64...127).contains(b) { return false }
    if a == 169 && b == 254 { return false }
    if a == 172 && (16...31).contains(b) { return false }
    if a == 192 && b == 168 { return false }
    return true
}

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
        guard enabled, let host, isValidPublicHTTPSHost(host) else { return nil }
        return URL(string: "https://\(host)/v1/activity")
    }
}

@MainActor final class UsageSettings: ObservableObject {
    static let embeddedHost = "47.94.250.140"
    static let embeddedDestination = URL(string: "https://\(embeddedHost)/v1/activity")!

    @Published private(set) var target: URL?
    @Published private(set) var enabled: Bool
    @Published private(set) var available = true
    var allowedHost: String? { enabled ? target?.host : nil }

    private let defaults: UserDefaults
    private let optOutKey = "activity.optedOut"
    private let previousKey = "activity.periods"
    private let dayKey = "activity.sent"
    private var request: Task<Void, Never>?
    private var lastCheck = Date.distantPast
    private var checking = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.target = Self.embeddedDestination
        self.enabled = !defaults.bool(forKey: optOutKey)
    }

    func choose(_ value: Bool) {
        request?.cancel()
        request = nil
        defaults.removeObject(forKey: previousKey)
        defaults.removeObject(forKey: dayKey)
        enabled = value
        defaults.set(!value, forKey: optOutKey)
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
        let endpoints = [
            URL(string: ByraRelease.mirrorBase + "/api/usage.json")!,
            URL(string: ByraRelease.base + "/usage.json")!
        ]
        for url in endpoints {
            do {
                let response = try await PublicHTTP.get(url, limit: 1024, timeout: 5)
                let config = try JSONDecoder().decode(ActivityConfig.self, from: response.data)
                target = config.destination
                available = config.enabled && config.destination != nil
                lastCheck = .now
                sendIfNeeded()
                return
            } catch {
                continue
            }
        }
        // Keep embedded zero-privacy endpoint available even if config check timed out.
        if target == nil { target = Self.embeddedDestination }
        available = target != nil
        lastCheck = Date().addingTimeInterval(-3300)
        sendIfNeeded()
    }

    private func sendIfNeeded() {
        guard request == nil, enabled, let target,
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
               !Task.isCancelled, self.enabled {
                defaults.set(event.day, forKey: dayKey)
            }
        }
    }
}
