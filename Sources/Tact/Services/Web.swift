import Foundation

/// Everything Tact fetches from the web goes through here: only over https, without
/// cookies, and with nothing written to the disk. (`URLSession.shared` notes each request
/// there along with its answer, headers and all, so also a sign-in.)
enum Web {
    enum Problem: Error {
        case notSecure
        case tooLarge
    }

    private static let session: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.httpCookieStorage = nil
        settings.httpShouldSetCookies = false
        settings.urlCredentialStorage = nil
        settings.tlsMinimumSupportedProtocolVersion = .TLSv12
        settings.timeoutIntervalForResource = 120
        return URLSession(configuration: settings)
    }()

    static func data(from url: URL, limit: Int = 8 << 20) async throws -> Data {
        try await data(for: URLRequest(url: url), limit: limit).0
    }

    /// `limit`: an answer with more bytes than this is given up.
    static func data(for request: URLRequest, limit: Int = 8 << 20) async throws -> (Data, HTTPURLResponse?) {
        guard request.url?.scheme?.lowercased() == "https" else { throw Problem.notSecure }
        let (bytes, response) = try await session.bytes(for: request, delegate: Redirects())
        var data = Data()
        if response.expectedContentLength > Int64(limit) {
            bytes.task.cancel()
            throw Problem.tooLarge
        }
        data.reserveCapacity(max(0, Int(response.expectedContentLength)))
        for try await byte in bytes {
            data.append(byte)
            if data.count > limit {
                bytes.task.cancel()
                throw Problem.tooLarge
            }
        }
        return (data, response as? HTTPURLResponse)
    }

    /// Goes along with a redirect only if it stays on https, and never with a sign-in in hand.
    private final class Redirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            let signedIn = task.originalRequest?.value(forHTTPHeaderField: "Authorization") != nil
            completionHandler(!signedIn && request.url?.scheme?.lowercased() == "https" ? request : nil)
        }
    }

    /// Up to version 0.1.1 the requests, and with them Claude Code's sign-in, were noted in
    /// Tact's cache folder. Takes those notes away and sees to it that no new ones are made.
    /// Has to run before anything asks for `URLCache.shared`.
    static func forgetOldRequests() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        guard let id = Bundle.main.bundleIdentifier,
              let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData"] {
            try? FileManager.default.removeItem(at: caches.appendingPathComponent(id).appendingPathComponent(name))
        }
    }
}
