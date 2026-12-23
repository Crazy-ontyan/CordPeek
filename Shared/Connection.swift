import Foundation

struct JoinedServer: Decodable, Identifiable {
    let id: String
    let name: String
    let primary: Bool

    func base(_ root: URL) -> URL {
        primary ? root : root.appendingPathComponent("servers").appendingPathComponent(id)
    }

    static func list(_ root: URL, route: CloudRoute?) async throws -> [JoinedServer] {
        struct Directory: Decodable { let servers: [JoinedServer] }
        let request = URLRequest(url: root.appendingPathComponent("servers"), timeoutInterval: 10)
        let (data, response) = try await BotTransport.direct(route?.request(request) ?? request)
        // A pre-multi-server bot exposes only the original config endpoint.
        if response.statusCode == 404 { return [] }
        guard response.statusCode != 401 && response.statusCode != 403 else { throw BotTransport.Failure.unauthorized }
        guard response.statusCode == 200, data.count < 1024 * 1024,
              let entries = try? JSONDecoder().decode(Directory.self, from: data).servers,
              entries.allSatisfy({ Profile.validID($0.id) }), Set(entries.map(\.id)).count == entries.count,
              entries.filter(\.primary).count <= 1 else { throw BotConfig.Failure.incompatible }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

struct BotConfig: Decodable {
    let guild_id: String
    let user_ids: [String]
    let name: String
    var inbox_channels: [InboxChannel]? = nil
    var inbox_link: Bool? = nil
    var inbox_member: String? = nil

    var valid: Bool {
        Profile.validID(guild_id) && user_ids.count <= ActivityList.limit
            && Set(user_ids).count == user_ids.count && user_ids.allSatisfy(Profile.validID)
    }

    static func linked(serverSource: String, source: String) -> Bool {
        guard !serverSource.isEmpty, !source.isEmpty,
              let guilds = Profile.endpoint(serverSource), guilds.lastPathComponent == "guilds",
              let users = Profile.endpoint(source) else { return false }
        let base = guilds.deletingLastPathComponent()
        return (base.lastPathComponent == "v1" || CloudRoute.scope(base) != nil) && users == base.appendingPathComponent("users")
    }

    func reconnecting(_ base: URL, serverSource: String, source: String, first: String) -> Bool {
        Self.linked(serverSource: serverSource, source: source)
            && Profile.endpoint(serverSource) == base.appendingPathComponent("guilds")
            && Destination(first)?.server == guild_id
    }

    static func base(_ value: String) -> URL? {
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = Profile.endpoint(raw),
              ["", "/"].contains(url.path) else { return nil }
        return url.appendingPathComponent("v1")
    }

    enum Failure: Error { case members, offline, incompatible }

    static func check(_ base: URL, route: CloudRoute? = nil) async throws -> BotConfig {
        let url = base.appendingPathComponent("config")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 16)
        var test = request
        if let route {
            guard let cloud = route.request(request) else { throw BotTransport.Failure.pairing }
            test = cloud
        }
        // A connection test must actually reach the selected service.
        let (data, http) = try await BotTransport.direct(test)
        if http.statusCode == 401 || http.statusCode == 403 { throw BotTransport.Failure.unauthorized }
        if http.statusCode == 409 { throw Failure.members }
        if http.statusCode == 503 { throw Failure.offline }
        guard http.statusCode == 200, data.count < 1024 * 1024,
              let config = try? JSONDecoder().decode(Self.self, from: data), config.valid
        else { throw Failure.incompatible }
        guard config.inbox_member == route?.member?.id,
              route?.member == nil || config.guild_id == route?.member?.guild_id else { throw BotTransport.Failure.unauthorized }
        return config
    }
}

// A single paste binds IDs to the intended endpoint without an App Group.
struct WidgetInput {
    let target: String
    let source: String

    static func copy(_ target: String, source: String) -> String {
        source.isEmpty ? target : source + "|" + target
    }

    init(_ raw: String, fallback: String = "") {
        guard let divider = raw.firstIndex(of: "|") else {
            target = raw
            source = fallback
            return
        }
        let base = String(raw[..<divider]).trimmingCharacters(in: .whitespacesAndNewlines)
        source = base.isEmpty ? "invalid:" : base
        target = String(raw[raw.index(after: divider)...])
    }
}

enum LiveRefresh {
    struct Change: Decodable { let revision: String }

    static func url(_ source: String, after revision: String) -> URL? {
        guard revision.utf8.count == 24, revision.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              !source.isEmpty, let endpoint = Profile.endpoint(source),
              ["users", "guilds"].contains(endpoint.lastPathComponent),
              endpoint.deletingLastPathComponent().lastPathComponent == "v1" || CloudRoute.scope(endpoint) != nil else { return nil }
        return endpoint.deletingLastPathComponent().appendingPathComponent("changes")
            .appendingPathComponent(endpoint.lastPathComponent)
            .appending(queryItems: [URLQueryItem(name: "after", value: revision)])
    }

    // Revisions travel with the data. A change during image loading is caught on the first poll.
    static func wait(_ source: String, after revision: String?, fallback: Int, musicEnds: [Date] = []) async throws -> Bool {
        let now = Date()
        guard let revision, let target = url(source, after: revision) else {
            let deadline = MusicReload.date(fetched: now, regular: now.addingTimeInterval(Double(fallback)), ends: musicEnds)
            try await Task.sleep(for: .seconds(deadline.timeIntervalSince(now)))
            return false
        }
        let regular = now.addingTimeInterval(30)
        let deadline = MusicReload.date(fetched: now, regular: regular, ends: musicEnds)
        guard deadline < regular else { return try await poll(target, after: revision) }
        // Cancel the long poll at the track boundary. A network timeout
        // would trigger a second attempt over the backup route instead.
        return try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask { try await poll(target, after: revision) }
            group.addTask {
                try await Task.sleep(for: .seconds(deadline.timeIntervalSince(now)))
                return false
            }
            defer { group.cancelAll() }
            return try await group.next() ?? false
        }
    }

    private static func poll(_ target: URL, after revision: String) async throws -> Bool {
        do {
            let request = URLRequest(url: target, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            let (data, response) = try await BotTransport.data(for: request)
            if response.statusCode == 200,
               let change = try? JSONDecoder().decode(Change.self, from: data) {
                if change.revision == revision { return false }
                // Coalesce bursts of Discord events.
                try await Task.sleep(for: .milliseconds(200))
                return true
            }
        } catch {
            try Task.checkCancellation()
        }
        try await Task.sleep(for: .seconds(3))
        return false
    }
}

struct Registration {
    let base: URL
    let origin: String
    let invite: String?

    init?(_ raw: String) {
        guard var parts = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil,
              ["", "/", "/v1", "/v1/"].contains(parts.path) else { return nil }
        if let fragment = parts.fragment {
            guard fragment.range(of: #"^invite=[0-9a-f]{64}\z"#, options: .regularExpression) != nil else { return nil }
            invite = String(fragment.dropFirst(7))
        } else { invite = nil }
        parts.fragment = nil
        parts.scheme = "https"
        parts.host = host.lowercased()
        parts.path = ""
        guard let root = parts.url else { return nil }
        origin = root.absoluteString
        base = root.appendingPathComponent("v1")
    }
}
