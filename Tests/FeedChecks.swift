import Foundation

/// Run as a separate macOS process. No accounts, personal caches, or iPhone needed.
@main struct FeedChecks {
    static func expectFailure(_ body: () throws -> Void) {
        do { try body(); fatalError("Expected an error") } catch {}
    }

    static func decode(_ json: String) throws -> FeedPayload {
        try JSONDecoder().decode(FeedPayload.self, from: Data(json.utf8))
    }

    static func row(_ number: Int) -> Data {
        Data("""
        <li><span>2026-12-24</span><a href="../info/1075/\(number).htm">校园新闻 \(number)</a></li>
        <li><span>2026-02-31</span><a href="info/1075/234.htm">错误日期</a></li>
        <li><span>2026-12-24</span><a href="https://example.org/info/1/2.htm">站外链接</a></li>
        """.utf8)
    }

    static func releaseTests() throws {
        let os = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
        let old = ReleaseVersion("2.3.0", build: "10")!
        let local = ReleaseVersion("2.4", build: "11")!
        precondition(old < local && local == ReleaseVersion("2.4.0", build: "11"))
        precondition(ReleaseVersion("2.3.10")! > ReleaseVersion("2.3.2")!)
        precondition(ReleaseVersion("2.4.0", build: "12")! > local)
        precondition(ReleaseVersion("2.4.0/evil") == nil)
        let data = try Data(contentsOf: URL(fileURLWithPath: "docs/source.json"))
        guard let latest = try ByraRelease.latest(data, local: ReleaseVersion("0")!, os: os) else { fatalError() }
        let domain = "Byra.ReminderCheck." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let now = Date()
        precondition(ReminderPolicy.shouldPresent(latest, defaults: prefs, at: now))
        ReminderPolicy.acknowledge(latest, defaults: prefs, at: now)
        precondition(!ReminderPolicy.shouldPresent(latest, defaults: prefs, at: now.addingTimeInterval(86_399)))
        precondition(ReminderPolicy.shouldPresent(latest, defaults: prefs, at: now.addingTimeInterval(86_400)))
        let file = URL(fileURLWithPath: "docs/downloads/" + latest.fileName)
        let bytes = try Data(contentsOf: file)
        try latest.verify(bytes)
        var tampered = bytes
        tampered[tampered.count-1] ^= 1
        expectFailure { try latest.verify(tampered) }
        let same = try ByraRelease.latest(data, local: ReleaseVersion(latest.version, build: latest.buildVersion)!, os: os)
        precondition(same == nil)
        let dev = try ByraRelease.latest(data, local: ReleaseVersion("999")!, os: os)
        precondition(dev == nil)
        let link = URLComponents(url: latest.installationURL!, resolvingAgainstBaseURL: false)!
        precondition(link.scheme == "sidestore" && link.host == "install" && link.queryItems?.first?.value == latest.downloadURL)
        let source = String(decoding: data, as: UTF8.self)
        var catalog = try JSONSerialization.jsonObject(with: data) as! [String:Any]
        var apps = catalog["apps"] as! [[String:Any]]
        var versions = apps[0]["versions"] as! [[String:Any]]
        versions[0]["minOSVersion"] = "99.0"
        apps[0]["versions"] = versions
        catalog["apps"] = apps
        let compatible = try ByraRelease.latest(JSONSerialization.data(withJSONObject: catalog), local: ReleaseVersion("0")!, os: os)
        precondition(compatible?.version == versions[1]["version"] as? String)
        for bad in [source.replacingOccurrences(of: "dam-creator.github.io", with: "example.org"),
                    source.replacingOccurrences(of: ByraRelease.bundleID, with: "other.app"),
                    source.replacingOccurrences(of: latest.sha256, with: "broken")] {
            expectFailure { _ = try ByraRelease.latest(Data(bad.utf8), local: ReleaseVersion("0")!, os: os) }
        }
        print("PASS versions, app identity, download host, checksum and SideStore URL · \(latest.version)")
    }

    @MainActor static func main() async throws {
        let feed = try decode(#"{"sources":[{},null,{"name":"学生处"}],"mapEvents":[true,{"title":"活动"}],"items":[null,1,{"title":" "},{"title":"通知","id":9007199254740993,"ts":" 1798171200 ","imgs":[null,1,"https://example.org/a.png"],"account":"北邮微教务","body":{}},{"title":"重复","id":"9007199254740993"}]}"#)
        precondition(feed.items.count == 2 && feed.sources.count == 1 && feed.mapEvents.count == 1)
        precondition(feed.items[0].id == "9007199254740993" && feed.items[0].imgs?.count == 1)
        precondition(feed.entries().count == 1 && feed.items[0].ts == 1798171200)
        let top = try decode(#"[{"title":" A","ts":"Infinity","id":42.0},null,{"title":"B","ts":"NaN"}]"#)
        precondition(top.items.count == 2 && top.items[0].id == "42" && top.items.allSatisfy { $0.ts == nil })
        for invalid in ["[]", "{}", "[null]", #"{"items":[{"title":false},null]}"#, #"[{"title":" "}]"#] {
            expectFailure { _ = try decode(invalid) }
        }
        for endpoint in OfficialPage.all {
            let rows = try endpoint.parse(row(123))
            precondition(rows.count == 1 && rows.first?.url.hasPrefix("https://" + endpoint.url.host! + "/") == true)
            expectFailure { _ = try endpoint.parse(Data("<html>unsupported</html>".utf8)) }
            let multi = #"<li><a title="外链" href="https://example.org/">站外链接</a><span>2026-01-20</span><a href="../../info/1033/101.htm"><strong>校园通知</strong></a></li>"#
            let one = try endpoint.parse(Data(multi.utf8))
            precondition(one.first?.title == "校园通知")
        }
        print("PASS malformed rows, mixed types, date validation, deduplication and host restriction")
        let key = "Byra.Checks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: key)!
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        defer {
            defaults.removePersistentDomain(forName: key)
            try? FileManager.default.removeItem(at: temp)
        }
        defaults.set(false, forKey: "includeWechatFeed")
        let initial = FeedStore(defaults: defaults, directory: temp, loader: { endpoint, etag in
            precondition(endpoint.page != nil && etag == nil)
            return PublicReply(code: 200, data: row(100), etag: "first")
        }, defaultToBeijing: false)
        await initial.refresh()
        let count = OfficialPage.all.count
        precondition(initial.diagnostics.count == count && initial.message == nil && !initial.entries.isEmpty)
        let prevRev = initial.revision
        let partial = FeedStore(defaults: defaults, directory: temp, loader: { endpoint, etag in
            precondition(etag == "first")
            switch endpoint.id {
            case "school": throw URLError(.timedOut)
            case "study": return PublicReply(code: 200, data: Data(), etag: "corrupt")
            case "students": return PublicReply(code: 200, data: row(200), etag: "updated")
            default: return PublicReply(code: 304, data: Data(), etag: nil)
            }
        }, defaultToBeijing: false)
        await partial.refresh()
        precondition(partial.entries.count == initial.entries.count + 1)
        precondition(partial.message != nil && partial.diagnostics["school"]?.contains("超时") == true)
        let unchangedRev = partial.revision
        let offline = FeedStore(defaults: defaults, directory: temp, loader: { _,_ in throw URLError(.notConnectedToInternet) }, defaultToBeijing: false)
        await offline.refresh()
        precondition(offline.entries.map(\.id) == partial.entries.map(\.id))
        precondition(offline.lastSync == partial.lastSync && offline.message != nil)
        let sameCheck = FeedStore(defaults: defaults, directory: temp, loader: { _,_ in PublicReply(code: 304, data: Data(), etag: nil) }, defaultToBeijing: false)
        let revBefore304 = sameCheck.revision
        await sameCheck.refresh()
        precondition(sameCheck.revision == revBefore304 && prevRev >= 0 && unchangedRev >= 0)
        let switching = FeedStore(defaults: defaults, directory: temp, loader: { endpoint,_ in
            if endpoint.page != nil {
                try await Task.sleep(nanoseconds: 100_000_000)
                return PublicReply(code: 200, data: row(300), etag: nil)
            }
            return PublicReply(code: 200, data: Data(#"[{"title":"自定义源"}]"#.utf8), etag: nil)
        }, defaultToBeijing: false)
        let oldRefresh = Task { await switching.refresh() }
        try await Task.sleep(nanoseconds: 30_000_000)
        await switching.save(FeedSource(name: "自定义", url: URL(string: "https://example.org/feed.json")!))
        await oldRefresh.value
        precondition(switching.entries.count == 1 && switching.entries[0].title == "自定义源")
        print("PASS independent caches, 304, partial failure, stale retention, offline restart and source switching")
        let a = ActivityPayload.make(at: CampusTime.parse("2026-12-26")!, version: "2.4.0", previous: nil)
        let b = ActivityPayload.make(at: CampusTime.parse("2026-12-27")!, version: a.version, previous: a)
        let c = ActivityPayload.make(at: CampusTime.parse("2026-12-28")!, version: a.version, previous: b)
        let d = ActivityPayload.make(at: CampusTime.parse("2027-01-01")!, version: a.version, previous: c)
        precondition(a.weekly == b.weekly && a.daily != b.daily && a.monthly == c.monthly)
        precondition(b.weekly != c.weekly && c.monthly != d.monthly && c.weekly == d.weekly)
        precondition(ActivityConfig(enabled: true, host: "example.com").destination?.scheme == "https")
        precondition(ActivityConfig(enabled: true, host: "47.94.250.140").destination?.absoluteString == "https://47.94.250.140/v1/activity")
        for host in ["localhost", "bad.test/a", "a.b@x.com", "example.com:123", "127.0.0.1", "10.0.0.5", "192.168.1.1", "172.16.0.1", "169.254.1.1", "0.0.0.0", "256.1.1.1"] {
            precondition(ActivityConfig(enabled: true, host: host).destination == nil)
        }
        let publishedUsage = try JSONDecoder().decode(ActivityConfig.self, from: Data(contentsOf: URL(fileURLWithPath: "docs/usage.json")))
        precondition(publishedUsage.enabled && publishedUsage.destination?.host == "47.94.250.140")
        let usage = UsageSettings(defaults: defaults)
        precondition(usage.enabled && usage.allowedHost == "47.94.250.140")
        usage.choose(false)
        precondition(!usage.enabled && usage.allowedHost == nil)
        usage.choose(true)
        precondition(usage.enabled && usage.allowedHost == "47.94.250.140")
        print("PASS embedded zero-privacy stats, opt-out toggle, public IPv4/host validation, daily/weekly/monthly rotation")
        try releaseTests()
        if CommandLine.arguments.contains("--live") {
            defaults.removePersistentDomain(forName: key)
            let live = FeedStore(defaults: defaults, directory: temp.appendingPathComponent("live"))
            await live.refresh()
            print("LIVE \(live.entries.count) unique entries · \(live.diagnostics)")
            precondition(!live.entries.isEmpty)
            let published = try await ByraRelease.check(version: "0", build: "0")
            guard let published, let url = URL(string: published.downloadURL) else { fatalError("Missing published version") }
            let package = try await PublicHTTP.get(url, limit: published.size, timeout: 25, accept: "*/*")
            try published.verify(package.data)
            print("PASS online manifest and IPA verification · \(published.version) · \(published.size) bytes")
        }
        if let index = CommandLine.arguments.firstIndex(of: "--fixture") {
            let legacy = try FeedPart(FeedCache(url: FeedSource.legacy.url, data: Data(contentsOf:
                URL(fileURLWithPath: CommandLine.arguments[index+1])), etag: nil, synced: .now))
            print("PASS existing feed · \(legacy.entries.count) articles")
        }
    }
}
