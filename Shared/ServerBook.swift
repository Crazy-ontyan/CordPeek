import Foundation

struct InboxChannel: Codable, Equatable, Identifiable {
    let id: String
    let name: String
}

struct ServerRecord: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var target: String
    var title: String
    var guildAPI = ""
    var filter = ""
    var shortcut = false
    var favorites: [String] = []
    var names: [String: FavoriteName] = [:]
    var subscriptions: [InboxChannel] = []
    var mentionID = ""
    var mentionsOnly = false

    var guild: String { Destination(target)?.server ?? "" }
    var base: URL? {
        guard let url = Profile.endpoint(guildAPI), !guildAPI.isEmpty,
              url.lastPathComponent == "guilds" else { return nil }
        return url.deletingLastPathComponent()
    }
    var usersAPI: String { base?.appendingPathComponent("users").absoluteString ?? "" }
    var bot: Bool { !usersAPI.isEmpty }
    var name: String { title.isEmpty ? (guild.isEmpty ? "Discord" : "Discord · …" + guild.suffix(5)) : title }
    var displayURL: String {
        guard let base else { return Destination(target)?.url.absoluteString ?? target }
        if let route = CloudKeychain.read(base) { return route.origin }
        var root = URLComponents(url: base, resolvingAgainstBaseURL: false)
        root?.path = ""
        return root?.string ?? ""
    }

    // Changes to the bot's permissions must not silently unsubscribe this device.
    func channelChoices(_ available: [InboxChannel]?) -> [InboxChannel] {
        let valid = available?.filter { Profile.validID($0.id) } ?? []
        let ids = Set(valid.map(\.id))
        return valid + subscriptions.filter { !ids.contains($0.id) }
    }

    static func publicTarget(_ text: String) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), url.scheme == "https", url.host == "discord.com",
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.port == nil else { return nil }
        if let dest = Destination(raw), dest.server != "@me" { return raw }
        let p = url.pathComponents
        if p.count == 3, p[1] == "channels", Profile.validID(p[2]) { return p[2] }
        if p.count == 6, p[1] == "api", p[2] == "v10", p[3] == "guilds", p[5] == "widget.json", Profile.validID(p[4]) { return p[4] }
        return nil
    }
}

struct ServerBook: Codable, Equatable {
    var servers: [ServerRecord] = []
    var selected = ""
    var activity = ""
    var lanyard: [String] = []
    var lanyardNames: [String: FavoriteName] = [:]
    var legacyAPI = ""
    var legacyIDs: [String] = []
    var current: ServerRecord? { servers.first { $0.id == selected } ?? servers.first }
    var other: ServerRecord? { servers.first { $0.id != current?.id } }
    var provider: ServerRecord? { servers.first { $0.id == activity && $0.bot } }
    var source: String { provider?.usersAPI ?? (activity == "legacy" ? legacyAPI : "") }
    var favorites: [String] { provider?.favorites ?? (activity == "legacy" ? legacyIDs : lanyard) }
    var providerTitle: String { provider?.name ?? (activity == "legacy" ? "API" : "Lanyard") }

    mutating func update(_ record: ServerRecord) {
        if let index = servers.firstIndex(where: { $0.id == record.id }) { servers[index] = record }
        else { servers.append(record) }
    }
    mutating func selectServer(_ record: ServerRecord) {
        // Choose a default only for a new setup. Home has its own source picker.
        if record.bot && activity.isEmpty && lanyard.isEmpty && !servers.contains(where: \.bot) {
            activity = record.id
        }
        update(record)
        selected = record.id
    }

    mutating func remove(_ id: String) {
        servers.removeAll { $0.id == id }
        if selected == id { selected = servers.first?.id ?? "" }
        if activity == id { activity = servers.first(where: \.bot)?.id ?? "" }
    }
    mutating func setFavorites(_ ids: [String], server: String) {
        if let i = servers.firstIndex(where: { $0.id == server && $0.bot }) {
            servers[i].favorites = ids
            servers[i].names = servers[i].names.filter { ids.contains($0.key) }
        } else if server == "legacy" { legacyIDs = ids }
        else if server.isEmpty {
            lanyard = ids
            lanyardNames = lanyardNames.filter { ids.contains($0.key) }
        }
    }

    static let storageKey = "CordPeek.book.v2"
    static func load(_ defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: storageKey), var saved = try? JSONDecoder().decode(Self.self, from: data) {
            for i in saved.servers.indices {
                saved.servers[i].guildAPI = BotTransport.migratedAPI(saved.servers[i].guildAPI)
            }
            return saved
        }
        var book = ServerBook()
        func value(_ key: String) -> String { defaults.string(forKey: key) ?? "" }
        let ids = ActivityList.ids(value("groupIDs").isEmpty ? value("user") : value("groupIDs"))
        let api = value("source")
        let serverAPI = value("serverSource")
        let linked = BotConfig.linked(serverSource: serverAPI, source: api) && !value("target").isEmpty
        if !value("target").isEmpty {
            let first = ServerRecord(target: value("target"), title: value("label"), guildAPI: BotTransport.migratedAPI(serverAPI),
                                     filter: value("filter"), shortcut: defaults.bool(forKey: "shortcut"),
                                     favorites: linked ? ids : [])
            book.update(first)
            book.selected = first.id
            if linked { book.activity = first.id }
        }
        if !value("second").isEmpty { book.update(ServerRecord(target: value("second"), title: "")) }
        if !linked {
            if api.isEmpty { book.lanyard = ids }
            else { book.legacyAPI = api; book.legacyIDs = ids; book.activity = "legacy" }
        }
        book.save(defaults)
        return book
    }
    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }
}
