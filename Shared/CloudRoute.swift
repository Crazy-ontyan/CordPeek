import Foundation
import Security

struct MemberGrant: Codable, Equatable {
    let id, key, guild_id: String
    var header: String? {
        guard Profile.validID(id), Profile.validID(guild_id),
              key.range(of: #"^[0-9a-f]{64}\z"#, options: .regularExpression) != nil else { return nil }
        return id + "." + key
    }
}

// Credentials live only in the shared keychain, bound to one HTTPS origin.
struct CloudRoute: Codable, Equatable {
    let origin: String
    let key: String
    var backup: String? = nil
    var member: MemberGrant? = nil

    static func account(_ url: URL) -> String? {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.fragment == nil,
              let host = url.host?.lowercased(), !host.isEmpty,
              url.path == "/v1" || url.path.hasPrefix("/v1/") else { return nil }
        // Preserve the keychain identifier used by previously paired installs.
        if host.hasSuffix(".ts.net"), url.port == nil { return host }
        return "https://" + host + (url.port.map { ":\($0)" } ?? "")
    }

    // Keep existing credentials at the original account. A secondary server gets
    // its own keychain entry, including its own independently revocable member grant.
    static func scope(_ url: URL) -> String? {
        let parts = url.pathComponents
        guard parts.count >= 4, parts[1] == "v1", parts[2] == "servers",
              Profile.validID(parts[3]) else { return nil }
        return parts[3]
    }

    static func storageAccount(_ url: URL) -> String? {
        guard let account = account(url) else { return nil }
        return account + (scope(url).map { "/servers/" + $0 } ?? "")
    }

    func request(_ original: URLRequest) -> URLRequest? {
        guard let url = original.url, let account = Self.account(url), original.httpMethod == "GET",
              key.utf8.count == 64, key.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        guard account == origin || (!account.contains("/") &&
            origin.range(of: #"^https://[a-z0-9-]+\.[a-z0-9-]+\.workers\.dev\z"#, options: .regularExpression) != nil)
        else { return nil }
        let path = parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        let prefix = Self.scope(url).map { "/v1/servers/" + $0 } ?? "/v1"
        guard path.hasPrefix(prefix + "/") else { return nil }
        let operation = String(path.dropFirst(prefix.count))
        guard (path == "/v1/servers" || operation.range(of: #"^/(config|(users|guilds|inbox)/[1-9][0-9]{14,19}|changes/(users|guilds)\?after=[0-9a-f]{24})\z"#,
                         options: .regularExpression) != nil),
              let destination = URL(string: origin + path) else { return nil }
        var request = URLRequest(url: destination, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: original.timeoutInterval)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        if let member, let header = member.header,
           operation == "/config" || operation.hasPrefix("/inbox/") || operation == "/guilds/" + member.guild_id {
            if let scope = Self.scope(url), scope != member.guild_id { return nil }
            request.setValue(header, forHTTPHeaderField: "X-CordPeek-Member")
        }
        return request
    }
}

enum CloudKeychain {
    private static func query(_ url: URL) -> [String: Any]? {
        guard let group = WidgetStore.container?.id, let account = CloudRoute.storageAccount(url) else { return nil }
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

    static func linkCode(_ raw: String) -> String? {
        // On mobile, Discord can copy the complete ephemeral reply including formatting.
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 2048 else { return nil }
        let tokens = text.split(whereSeparator: { $0.isWhitespace || $0.asciiValue == 96 })
        guard let token = tokens.last, token.utf8.count == 32,
              token.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              tokens.count == 1 || text.hasPrefix("CordPeek →") else { return nil }
        return String(token).lowercased()
    }

    static func verifyMember(_ code: String, base: URL, guild: String, route: CloudRoute) async throws -> CloudRoute {
        guard let code = linkCode(code),
              CloudRoute.account(base) == route.origin,
              var request = route.request(URLRequest(url: base.appendingPathComponent("config"), timeoutInterval: 12))
        else { throw Failure.pairing }
        request.url = base.appendingPathComponent("member")
        request.httpMethod = "POST"
        request.httpBody = Data()
        request.setValue(nil, forHTTPHeaderField: "X-CordPeek-Member")
        request.setValue(code, forHTTPHeaderField: "X-CordPeek-Code")
        let (data, http) = try await direct(request)
        guard http.statusCode == 200, data.count < 2048,
              let grant = try? JSONDecoder().decode(MemberGrant.self, from: data),
              grant.header != nil, grant.guild_id == guild else { throw Failure.pairing }
        var updated = route
        updated.member = grant
        return updated
    }

    static func migratedAPI(_ raw: String) -> String {
        guard let old = URL(string: raw), old.host?.hasSuffix(".ts.net") == true,
              let previous = CloudKeychain.read(old), let link = Registration(previous.origin),
              previous.request(URLRequest(url: old.deletingLastPathComponent().appendingPathComponent("config"))) != nil,
              let host = old.host else { return raw }
        let migrated = CloudRoute(origin: link.origin, key: previous.key, backup: "https://" + host)
        guard CloudKeychain.save(migrated, for: link.base) else { return raw }
        return link.base.appendingPathComponent("guilds").absoluteString
    }

    static func data(for request: URLRequest) async throws -> Result {
        let route = request.url.flatMap { CloudKeychain.read($0) }
        return try await send(request, route: route, using: direct)
    }

    static func send(_ original: URLRequest, route: CloudRoute?,
                     using fetch: (URLRequest) async throws -> Result) async throws -> Result {
        if let route, let cloud = route.request(original) {
            // Never retry a personal inbox request via a shared, unverified connection.
            if cloud.value(forHTTPHeaderField: "X-CordPeek-Member") != nil {
                let result = try await fetch(cloud)
                if result.1.statusCode == 403, cloud.url?.deletingLastPathComponent().lastPathComponent == "guilds" {
                    // A revoked identity may still use the original public roster.
                    var shared = cloud
                    shared.setValue(nil, forHTTPHeaderField: "X-CordPeek-Member")
                    return try await fetch(shared)
                }
                return result
            }
            let backup = route.backup.flatMap { raw -> URLRequest? in
                guard let link = Registration(raw), link.base.host?.hasSuffix(".ts.net") == true,
                      link.origin == raw, link.invite == nil, let url = cloud.url,
                      let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let target = URL(string: raw + parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? ""))
                else { return nil }
                return URLRequest(url: target, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: original.timeoutInterval)
            }
            let canRetry = cloud.url != original.url || backup != nil
            do {
                let result = try await fetch(cloud)
                let status = result.1.statusCode
                if !canRetry || (status != 429 && status < 500) { return result }
            } catch {
                if !canRetry || (error as? URLError)?.code == .cancelled || error is CancellationError { throw error }
            }
            try Task.checkCancellation()
            if let backup { return try await fetch(backup) }
        }
        try Task.checkCancellation()
        // Never attach the bearer key to a fallback request.
        return try await fetch(original)
    }
}
