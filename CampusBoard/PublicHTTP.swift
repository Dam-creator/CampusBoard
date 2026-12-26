import Foundation

/// Only public, anonymous requests use this session. It cannot see academic login cookies.
struct PublicReply {
    let code: Int
    let data: Data
    let etag: String?
}

enum PublicFailure: LocalizedError {
    case status(Int), oversized, redirected, unreadable, incompatible, invalidRelease, checksum
    var errorDescription: String? {
        switch self {
        case .status(let code): return "服务器返回 HTTP \(code)"
        case .oversized: return "响应超出大小限制"
        case .redirected: return "地址跳转异常"
        case .unreadable: return "未读到有效资讯，已保留原数据"
        case .incompatible: return "请先升级 iOS 再安装此版本"
        case .invalidRelease: return "更新信息不完整或来源不正确"
        case .checksum: return "安装包校验失败，请重新检查更新"
        }
    }
}

func syncReason(_ error: Error) -> String {
    switch (error as? URLError)?.code {
    case .timedOut: return "请求超时"
    case .notConnectedToInternet: return "当前没有网络"
    case .cannotFindHost, .dnsLookupFailed: return "域名解析失败"
    case .networkConnectionLost: return "网络连接中断"
    case .cannotConnectToHost: return "服务器无法连接"
    case .secureConnectionFailed, .serverCertificateUntrusted: return "安全连接失败"
    default: return error is DecodingError ? "数据格式异常" : error.localizedDescription
    }
}

private final class DownloadGuard: NSObject, URLSessionDownloadDelegate {
    let limit: Int64
    init(limit: Int) { self.limit = Int64(limit) }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit || totalBytesExpectedToWrite > limit {
            downloadTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}


    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum PublicHTTP {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.httpMaximumConnectionsPerHost = 2
        config.timeoutIntervalForResource = 120
        return URLSession(configuration: config)
    }()

    static func submitActivity(_ data: Data, to url: URL) async throws -> Bool {
        guard url.scheme == "https", url.path == "/v1/activity", data.count <= 2048 else { return false }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (file, response) = try await session.download(for: request, delegate: DownloadGuard(limit: 1024))
        defer { try? FileManager.default.removeItem(at: file) }
        return response.url == url && (response as? HTTPURLResponse)?.statusCode == 204
    }

    static func submitFeedback(_ data: Data, to url: URL) async throws -> Bool {
        guard url.scheme == "https", url.path == "/v1/feedback", data.count <= 3072 else { return false }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let (file, response) = try await session.download(for: request, delegate: DownloadGuard(limit: 1024))
        defer { try? FileManager.default.removeItem(at: file) }
        return response.url == url && (response as? HTTPURLResponse)?.statusCode == 204
    }

    static func submitProfile(_ data: Data, to url: URL) async throws -> Bool {
        guard url.scheme == "https", url.path == "/v1/profile", data.count <= 65536 else { return false }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let (file, response) = try await session.download(for: request, delegate: DownloadGuard(limit: 1024))
        defer { try? FileManager.default.removeItem(at: file) }
        return response.url == url && (response as? HTTPURLResponse)?.statusCode == 204
    }

    static func get(_ url: URL, etag: String? = nil, limit: Int = 16_000_000,
                    timeout: TimeInterval = 18, accept: String = "application/json") async throws -> PublicReply {
        guard url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else {
            throw URLError(.unsupportedURL)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let etag, etag.count < 512, etag.rangeOfCharacter(from: .newlines) == nil {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        for attempt in 0...1 {
            try Task.checkCancellation()
            do {
                let (file, response) = try await session.download(for: request, delegate: DownloadGuard(limit: limit))
                defer { try? FileManager.default.removeItem(at: file) }
                guard let http = response as? HTTPURLResponse, let finalURL = http.url,
                      finalURL.scheme == "https", finalURL.host?.lowercased() == url.host?.lowercased(),
                      (finalURL.port ?? 443) == (url.port ?? 443), finalURL.path == url.path, finalURL.query == url.query
                else { throw PublicFailure.redirected }
                if http.statusCode == 304 {
                    guard let etag else { throw PublicFailure.status(304) }
                    return PublicReply(code: 304, data: Data(), etag: etag)
                }
                if (300...399).contains(http.statusCode) { throw PublicFailure.redirected }
                guard http.statusCode == 200 else { throw PublicFailure.status(http.statusCode) }
                guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else {
                    throw PublicFailure.oversized
                }
                return PublicReply(code: 200, data: try Data(contentsOf: file, options: .mappedIfSafe), etag: http.value(forHTTPHeaderField: "ETag"))
            } catch {
                try Task.checkCancellation()
                if (error as? URLError)?.code == .cancelled { throw PublicFailure.oversized }
                let retry: Bool
                if case PublicFailure.status(let code) = error {
                    retry = [502, 503, 504].contains(code)
                } else {
                    retry = [.networkConnectionLost, .timedOut, .cannotConnectToHost, .dnsLookupFailed, .cannotFindHost]
                        .contains((error as? URLError)?.code ?? .unknown)
                }
                guard attempt == 0, retry else { throw error }
                try await Task.sleep(nanoseconds: UInt64.random(in: 350_000_000...800_000_000))
            }
        }
        throw URLError(.badServerResponse)
    }
}
