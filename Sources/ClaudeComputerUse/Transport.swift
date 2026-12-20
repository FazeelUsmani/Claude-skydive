import Foundation

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}

enum Transport {
    static func valid(_ key: String) -> Bool {
        (1...4096).contains(key.utf8.count) && key.utf8.allSatisfy({ (33...126).contains($0) })
    }
    private static var key: String? {
        guard let raw = getenv("ANTHROPIC_API_KEY"), let key = String(validatingCString: raw),
            valid(key)
        else { return nil }
        return key
    }

    static var configured: Bool { key != nil }

    @MainActor static func send(_ request: URLRequest, sessionKey: String) async throws -> Data {
        guard request.url?.absoluteString == "https://api.anthropic.com/v1/messages",
            let key = sessionKey.isEmpty ? Self.key : sessionKey, valid(key)
        else { throw Failure.credential }
        var outbound = request
        outbound.setValue(key, forHTTPHeaderField: "x-api-key")
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 60
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        try Task.checkCancellation()
        let (data, response) = try await session.data(for: outbound, delegate: NoRedirect())
        guard let http = response as? HTTPURLResponse else { throw Failure.transport }
        return try checked(data, status: http.statusCode)
    }

    static func checked(_ payload: Data, status: Int) throws -> Data {
        guard status == 200 else { throw Failure.api(status) }
        return payload
    }
}
