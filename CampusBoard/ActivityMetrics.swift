import Foundation
import Combine
import Security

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

/// Persistent random installation UUID stored in iOS Keychain so uninstall + reinstall on the same
/// device NEVER double-counts users or creates duplicate profiles. Contains zero personal data.
enum InstallIdentity {
    private static let service = "dev.johndan.campusboard.install"

    private static func keychainRead(account: String) -> String? {
        #if os(iOS)
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else { return nil }
        return text
        #else
        return nil
        #endif
    }

    private static func keychainSave(_ value: String, account: String) {
        #if os(iOS)
        guard let data = value.data(using: .utf8) else { return }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            _ = SecItemAdd(q.merging(attrs) { _, new in new } as CFDictionary, nil)
        }
        #endif
    }

    static func deviceID(defaults: UserDefaults = .standard) -> String {
        if let saved = keychainRead(account: "device_id") {
            if defaults.string(forKey: "byra.profile.id") != saved {
                defaults.set(saved, forKey: "byra.profile.id")
            }
            return saved
        }
        // Seamless migration from v2.6.0 profile ID so upgrading creates ZERO duplicate user
        let existing = defaults.string(forKey: "byra.profile.id")?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let resolved = (existing?.isEmpty == false) ? existing! : UUID().uuidString.lowercased()
        keychainSave(resolved, account: "device_id")
        defaults.set(resolved, forKey: "byra.profile.id")
        return resolved
    }

    static func firstInstallDay(defaults: UserDefaults = .standard) -> String {
        let today = CampusTime.format(.now, "yyyy-MM-dd")
        if let saved = keychainRead(account: "first_day") {
            if defaults.string(forKey: "activity.firstInstallDay") != saved {
                defaults.set(saved, forKey: "activity.firstInstallDay")
            }
            return saved
        }
        let existing = defaults.string(forKey: "activity.firstInstallDay")
        let resolved = (existing?.isEmpty == false) ? existing! : today
        keychainSave(resolved, account: "first_day")
        defaults.set(resolved, forKey: "activity.firstInstallDay")
        return resolved
    }

    static func readableDeviceModel() -> String {
        var sys = utsname()
        uname(&sys)
        let code = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let known: [String: String] = [
            "iPhone18,1": "iPhone 17 Pro", "iPhone18,2": "iPhone 17 Pro Max",
            "iPhone18,3": "iPhone 17", "iPhone18,4": "iPhone 17 Air",
            "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max",
            "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus", "iPhone17,5": "iPhone 16e",
            "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus",
            "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max",
            "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
            "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
            "iPhone14,5": "iPhone 13", "iPhone14,4": "iPhone 13 mini",
            "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        ]
        if let mapped = known[code] { return mapped }
        if code.hasPrefix("iPhone") || code.hasPrefix("iPad") { return code }
        return "iPhone"
    }
}

/// Zero academic privacy exposure: never sends student ID, password, cookies, grades, or notes.
/// Carries deduplicated Keychain random device_id, platform, device_model, college shortName,
/// first-activation cohort day, and boolean academics_logged_in flag.
struct ActivityPayload: Codable, Equatable {
    let day, daily, weekly, monthly, version, platform, college, cohort: String
    let device_id: String?
    let legacy_monthly: String?
    let device_model: String?
    let academics_logged_in: Bool?

    static func make(at date: Date, version: String, previous: Self?,
                     platform: String = "ios", college: String = "未设置", cohort: String? = nil,
                     deviceID: String? = nil, legacyMonthly: String? = nil,
                     deviceModel: String? = nil, academicsLoggedIn: Bool? = nil) -> Self {
        let day = CampusTime.format(date, "yyyy-MM-dd")
        let week = CampusTime.calendar.dateInterval(of: .weekOfYear, for: date)
        let sameWeek = previous.flatMap { CampusTime.parse($0.day) }.map { week?.contains($0) == true } ?? false
        func nonce() -> String { UUID().uuidString.lowercased() }
        let safeCollege = college.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self(
            day: day,
            daily: previous.flatMap { $0.day == day ? $0.daily : nil } ?? nonce(),
            weekly: previous.flatMap { sameWeek ? $0.weekly : nil } ?? nonce(),
            monthly: previous.flatMap { $0.day.prefix(7) == day.prefix(7) ? $0.monthly : nil } ?? nonce(),
            version: version,
            platform: platform,
            college: safeCollege.isEmpty ? "未设置" : String(safeCollege.prefix(24)),
            cohort: cohort ?? previous?.cohort ?? day,
            device_id: deviceID,
            legacy_monthly: legacyMonthly,
            device_model: deviceModel,
            academics_logged_in: academicsLoggedIn
        )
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

    /// Prevents Xcode Simulators and automated UI preview runs from polluting production analytics.
    static var isSimulatedEnvironment: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-demo-academics") || args.contains("-preview-welcome") || args.contains("-preview-sources")
        #endif
    }

    @Published private(set) var target: URL?
    @Published private(set) var enabled: Bool
    @Published private(set) var available = true
    var allowedHost: String? { enabled ? target?.host : nil }

    private let defaults: UserDefaults
    private let optOutKey = "activity.optedOut"
    private let previousKey = "activity.periods"
    private let sigKey = "activity.sentSignature"
    private var request: Task<Void, Never>?
    private var lastCheck = Date.distantPast
    private var checking = false
    private var latestAcademicsLoggedIn = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.target = Self.embeddedDestination
        self.enabled = !defaults.bool(forKey: optOutKey)
        _ = InstallIdentity.firstInstallDay(defaults: defaults)
    }

    private func currentCollegeLabel() -> String {
        if let raw = defaults.string(forKey: "primaryCollege"), !raw.isEmpty {
            return ChannelCatalog.channel(raw).shortName
        }
        return "未设置"
    }

    var legacyMonthlyToken: String? {
        guard let data = defaults.data(forKey: previousKey),
              let prev = try? JSONDecoder().decode(ActivityPayload.self, from: data) else { return nil }
        return prev.monthly
    }

    func choose(_ value: Bool) {
        request?.cancel()
        request = nil
        defaults.removeObject(forKey: sigKey)
        enabled = value
        defaults.set(!value, forKey: optOutKey)
        if value { sendIfNeeded(force: true) }
    }

    func syncState(academicsLoggedIn: Bool, force: Bool = false) {
        latestAcademicsLoggedIn = academicsLoggedIn
        sendIfNeeded(force: force)
    }

    func foreground(force: Bool = false, academicsLoggedIn: Bool? = nil) async {
        if let academicsLoggedIn { latestAcademicsLoggedIn = academicsLoggedIn }
        guard !Self.isSimulatedEnvironment else { return }
        guard !checking else { return }
        guard force || Date().timeIntervalSince(lastCheck) > 3600 else {
            sendIfNeeded(force: force)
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
                sendIfNeeded(force: force)
                return
            } catch {
                continue
            }
        }
        if target == nil { target = Self.embeddedDestination }
        available = target != nil
        lastCheck = Date().addingTimeInterval(-3300)
        sendIfNeeded(force: force)
    }

    private func sendIfNeeded(force: Bool = false) {
        guard !Self.isSimulatedEnvironment else { return }
        guard request == nil, enabled, let target,
              let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
        let previous = try? JSONDecoder().decode(ActivityPayload.self, from: defaults.data(forKey: previousKey) ?? Data())
        let cohort = InstallIdentity.firstInstallDay(defaults: defaults)
        let deviceID = InstallIdentity.deviceID(defaults: defaults)
        let college = currentCollegeLabel()
        let event = ActivityPayload.make(
            at: .now,
            version: version,
            previous: previous,
            platform: "ios",
            college: college,
            cohort: cohort,
            deviceID: deviceID,
            legacyMonthly: previous?.monthly,
            deviceModel: InstallIdentity.readableDeviceModel(),
            academicsLoggedIn: latestAcademicsLoggedIn
        )
        let signature = "\(event.day)|\(event.version)|\(event.college)|\(latestAcademicsLoggedIn ? 1 : 0)|\(deviceID)"
        guard force || signature != defaults.string(forKey: sigKey),
              let body = try? JSONEncoder().encode(event) else { return }
        defaults.set(body, forKey: previousKey)
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            guard !Task.isCancelled else { return }
            if (try? await PublicHTTP.submitActivity(body, to: target)) == true,
               !Task.isCancelled, self.enabled {
                defaults.set(signature, forKey: sigKey)
            }
        }
    }
}
