import Foundation

struct BotConfig: Decodable {
    let guild_id: String
    let user_ids: [String]
    let name: String

    var valid: Bool {
        Profile.validID(guild_id) && (1...ActivityList.limit).contains(user_ids.count)
            && Set(user_ids).count == user_ids.count && user_ids.allSatisfy(Profile.validID)
    }

    static func base(_ value: String) -> URL? {
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = Profile.endpoint(raw),
              ["", "/"].contains(url.path) else { return nil }
        return url.appendingPathComponent("v1")
    }

    enum Failure: Error { case members, offline, incompatible }

    static func check(_ base: URL) async throws -> BotConfig {
        let url = base.appendingPathComponent("config")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == url else { throw Failure.incompatible }
        if http.statusCode == 409 { throw Failure.members }
        if http.statusCode == 503 { throw Failure.offline }
        guard http.statusCode == 200, data.count < 16384,
              let config = try? JSONDecoder().decode(Self.self, from: data), config.valid
        else { throw Failure.incompatible }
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
