import Foundation
import Security

// Credentials live only in the shared keychain, bound to one HTTPS origin.
struct CloudRoute: Codable, Equatable {
    let origin: String
    let key: String

    static func account(_ url: URL) -> String? {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.fragment == nil,
              let host = url.host?.lowercased(), !host.isEmpty,
              url.path == "/v1" || url.path.hasPrefix("/v1/") else { return nil }
        // Preserve the keychain identifier used by previously paired installs.
        if host.hasSuffix(".ts.net"), url.port == nil { return host }
        return "https://" + host + (url.port.map { ":\($0)" } ?? "")
    }

    func request(_ original: URLRequest) -> URLRequest? {
        guard let url = original.url, let account = Self.account(url), original.httpMethod == "GET",
              key.utf8.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        guard account == origin || (!account.contains("/") &&
            origin.range(of: #"^https://[a-z0-9-]+\.[a-z0-9-]+\.workers\.dev\z"#, options: .regularExpression) != nil)
        else { return nil }
        let path = parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        guard path.range(of: #"^/v1/(config|(users|guilds|inbox)/[1-9][0-9]{14,19}|changes/(users|guilds)\?after=[0-9a-f]{24})\z"#,
                         options: .regularExpression) != nil,
              let destination = URL(string: origin + path) else { return nil }
        var request = URLRequest(url: destination, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: original.timeoutInterval)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        return request
    }
}

enum CloudKeychain {
    private static func query(_ url: URL) -> [String: Any]? {
        guard let group = WidgetStore.container?.id, let account = CloudRoute.account(url) else { return nil }
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccessGroup as String: group,
                kSecAttrService as String: "dev.personal.discordpeek.cloud.v1",
                kSecAttrAccount as String: account]
    }

    static func read(_ url: URL) -> CloudRoute? {
        guard var match = query(url) else { return nil }
        match[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(match as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(CloudRoute.self, from: data)
    }

    static func save(_ route: CloudRoute?, for base: URL) -> Bool {
        guard let match = query(base) else { return route == nil }
        guard let route else {
            let status = SecItemDelete(match as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        guard let data = try? JSONEncoder().encode(route) else { return false }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(match as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(match.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        return status == errSecSuccess && read(base) == route
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum BotTransport {
    enum Failure: Error { case pairing, unauthorized, invalidResponse }
    typealias Result = (Data, HTTPURLResponse)
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()

    static func direct(_ request: URLRequest) async throws -> Result {
        let (bytes, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == request.url,
              !(300..<400).contains(http.statusCode) else { throw Failure.invalidResponse }
        return (bytes, http)
    }

    static func enroll(_ url: Registration) async throws -> CloudRoute {
        guard let invite = url.invite else { throw Failure.pairing }
        var request = URLRequest(url: url.base.appendingPathComponent("enroll"), timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = Data()
        request.setValue("Invite " + invite, forHTTPHeaderField: "Authorization")
        let (bytes, http) = try await direct(request)
        struct Grant: Decodable { let key: String }
        guard http.statusCode == 200, bytes.count < 2048,
              let grant = try? JSONDecoder().decode(Grant.self, from: bytes) else { throw Failure.pairing }
        let route = CloudRoute(origin: url.origin, key: grant.key)
        guard route.request(URLRequest(url: url.base.appendingPathComponent("config"))) != nil else { throw Failure.pairing }
        return route
    }

    static func data(for request: URLRequest) async throws -> Result {
        let route = request.url.flatMap { CloudKeychain.read($0) }
        return try await send(request, route: route, using: direct)
    }

    static func send(_ original: URLRequest, route: CloudRoute?,
                     using fetch: (URLRequest) async throws -> Result) async throws -> Result {
        if let cloud = route?.request(original) {
            do {
                let result = try await fetch(cloud)
                let status = result.1.statusCode
                if cloud.url == original.url || (status != 429 && status < 500) { return result }
            } catch {
                if cloud.url == original.url || (error as? URLError)?.code == .cancelled || error is CancellationError { throw error }
            }
        }
        try Task.checkCancellation()
        // Never attach the bearer key to a fallback request.
        return try await fetch(original)
    }
}
