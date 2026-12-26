import Foundation
import CryptoKit

struct ReleaseVersion: Comparable {
    let components: [Int]
    let build: Int

    init?(_ text: String, build: String = "0") {
        func number(_ s: Substring) -> Int? {
            guard (1...9).contains(s.count), s.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(s)
        }
        let fields = text.split(separator: ".", omittingEmptySubsequences: false)
        let values = fields.compactMap(number)
        guard (1...3).contains(fields.count), fields.count == values.count,
              let n = number(build[...]) else { return nil }
        components = values + Array(repeating: 0, count: 3 - values.count)
        self.build = n
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.components != rhs.components { return lhs.components.lexicographicallyPrecedes(rhs.components) }
        return lhs.build < rhs.build
    }
}

struct ByraRelease: Decodable {
    let version, buildVersion, downloadURL, sha256, minOSVersion: String
    let size: Int
    let localizedDescription: String?
    static let bundleID = "dev.johndan.campusboard"
    static let mirrorBase = "https://47.94.250.140/byra"
    static let base = "https://dam-creator.github.io/CampusBoard"
    static let mirrorManifest = URL(string: mirrorBase + "/source.json")!
    static let manifest = URL(string: base + "/source.json")!
    static let backup = URL(string: "https://raw.githubusercontent.com/Dam-creator/CampusBoard/main/docs/source.json")!
    static let allowedBases = [mirrorBase, base]
    var fileName: String { "CampusBoard-\(version).ipa" }
    private var validPackage: Bool {
        ReleaseVersion(version, build: buildVersion) != nil &&
            Self.allowedBases.contains { downloadURL == "\($0)/downloads/\(fileName)" } &&
            (1...100_000_000).contains(size) &&
            sha256.utf8.count == 64 && sha256.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    var installationURL: URL? {
        guard validPackage else { return nil }
        var link = URLComponents()
        link.scheme = "sidestore"
        link.host = "install"
        link.queryItems = [URLQueryItem(name: "url", value: downloadURL)]
        return link.url
    }

    private struct Source: Decodable {
        struct App: Decodable {
            let bundleIdentifier: String
            let versions: [Record]
        }
        struct Record: Decodable {
            let release: ByraRelease?
            init(from decoder: Decoder) { release = try? ByraRelease(from: decoder) }
        }
        let apps: [App]
    }

    static func latest(_ data: Data, local: ReleaseVersion, os: OperatingSystemVersion) throws -> Self? {
        let source = try JSONDecoder().decode(Source.self, from: data)
        guard let app = source.apps.first(where: { $0.bundleIdentifier == bundleID }),
              app.versions.first?.release != nil else { throw PublicFailure.invalidRelease }
        guard let system = ReleaseVersion("\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)") else {
            throw PublicFailure.invalidRelease
        }
        var newerRequiresUpgrade = false
        var best: (ReleaseVersion, Self)?
        for item in app.versions {
            guard let release = item.release, let version = ReleaseVersion(release.version, build: release.buildVersion),
                  let minimum = ReleaseVersion(release.minOSVersion) else { throw PublicFailure.invalidRelease }
            guard version > local else { continue }
            guard release.validPackage else { throw PublicFailure.invalidRelease }
            guard system >= minimum else { newerRequiresUpgrade = true; continue }
            if best.map({ version > $0.0 }) ?? true { best = (version, release) }
        }
        if best == nil && newerRequiresUpgrade { throw PublicFailure.incompatible }
        return best?.1
    }

    static func check(version: String, build: String) async throws -> Self? {
        guard let local = ReleaseVersion(version, build: build) else { throw PublicFailure.invalidRelease }
        let sources = [mirrorManifest, manifest, backup]
        for url in sources {
            do {
                let reply = try await PublicHTTP.get(url, limit: 500_000, timeout: 6)
                return try latest(reply.data, local: local, os: ProcessInfo.processInfo.operatingSystemVersion)
            } catch {
                try Task.checkCancellation()
                if url == backup { throw error }
                if case PublicFailure.incompatible = error { throw error }
            }
        }
        throw PublicFailure.invalidRelease
    }

    func verify(_ bytes: Data) throws {
        guard bytes.count == size, bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]),
              SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == sha256.lowercased()
        else { throw PublicFailure.checksum }
    }

    func download() async throws -> URL {
        guard validPackage, let url = URL(string: downloadURL) else { throw PublicFailure.invalidRelease }
        let bytes = try await PublicHTTP.get(url, limit: size, timeout: 25, accept: "*/*").data
        try Task.checkCancellation()
        try verify(bytes)
        let folder = URL.cachesDirectory.appendingPathComponent("ByraUpdates", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(fileName)
        try bytes.write(to: file, options: .atomic)
        return file
    }
}
