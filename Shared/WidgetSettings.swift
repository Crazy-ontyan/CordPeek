import Foundation

enum LiveWidgetKind: String, CaseIterable {
    case activity = "PeekActivity"
    case servers = "DiscordPeek"
    case voice = "PeekVoice"
    case inbox = "PeekInbox"
}

struct FavoriteName: Codable, Equatable {
    let display: String
    let username: String?

    static func collect(favorites: [String], members: [Guild.Member], people: ActivityList) -> [String: Self] {
        let selected = Set(favorites)
        var names = [String: Self]()
        for member in members where member.bot == false {
            guard let id = member.id, selected.contains(id),
                  let name = member.username?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { continue }
            names[id] = Self(display: name, username: nil)
        }
        for profile in people.profiles {
            guard let user = profile.presence?.discord_user, selected.contains(user.id) else { continue }
            let display = user.global_name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            names[user.id] = Self(display: display.isEmpty ? user.username : display, username: user.username)
        }
        return names
    }
}

enum VoiceSelection {
    static let all = "all"

    static func identifier(server: String, room: String) -> String {
        "\(server)/\(room)"
    }

    // A stale selection must never silently broaden to all rooms on a different server.
    static func room(selection: String?, legacy: String?, server: String) -> String? {
        guard let selection else { return legacy ?? "" }
        if selection == all { return "" }
        let parts = selection.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == server, !parts[1].isEmpty,
              parts[1].allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return String(parts[1])
    }
}

/// An atomic snapshot keeps IDs paired with their intended API during edits.
struct WidgetSettings: Codable, Equatable {
    let favorites: [String]
    let source: String
    let first, second, serverSource: String
    let label, filter: String
    let shortcut: Bool
    let language: String
    // Optional for snapshots saved before the widget supported name selection.
    var names: [String: FavoriteName]? = nil
    var excluded: String? = nil
    var book: ServerBook? = nil

    func scope(_ id: String?, forActivity: Bool = false) -> WidgetSettings? {
        guard let book else { return id == nil ? self : nil }
        if forActivity && id == nil {
            if let provider = book.provider { return scope(provider.id, forActivity: true) }
            return self
        }
        if forActivity && id == "lanyard" {
            return WidgetSettings(favorites: book.lanyard, source: "", first: "", second: "", serverSource: "",
                                  label: "", filter: "", shortcut: false, language: language, names: book.lanyardNames)
        }
        guard let record = book.servers.first(where: { $0.id == (id ?? book.current?.id) }),
              !forActivity || record.bot else { return nil }
        let other = book.servers.first { $0.id != record.id }
        return WidgetSettings(favorites: record.favorites, source: record.usersAPI, first: record.target,
                              second: other?.target ?? "", serverSource: record.guildAPI, label: record.title,
                              filter: record.filter, shortcut: record.shortcut, language: language,
                              names: record.names, excluded: excluded, book: book)
    }

    func activity(large: Bool, position: Int, memberID: String? = nil, largeMemberIDs: [String]? = nil) -> WidgetInput {
        // nil keeps the existing group. An empty individual selection must stay empty.
        if let requested = large ? largeMemberIDs : memberID.map({ [$0] }) {
            var seen = Set<String>()
            let selected = requested.prefix(large ? ActivityList.limit : 1).filter {
                Profile.validID($0) && favorites.contains($0) && seen.insert($0).inserted
            }
            return WidgetInput(selected.joined(separator: ","), fallback: source)
        }
        let width = large ? ActivityList.limit : 1
        let slot = position > 0 && position <= (favorites.count + width - 1) / width ? position - 1 : 0
        let selected = favorites.dropFirst(slot * width).prefix(width).joined(separator: ",")
        return WidgetInput(selected, fallback: source)
    }

    func server(second useSecond: Bool) -> WidgetInput {
        if useSecond, let match = book?.servers.first(where: { $0.target == second && ($0.guildAPI != serverSource || second != first) }) {
            return WidgetInput(second, fallback: match.guildAPI)
        }
        return useSecond ? WidgetInput(second) : WidgetInput(first, fallback: serverSource)
    }

    // Resolve only the directory. Opening the picker should never trigger artwork downloads.
    func voiceChannels(using fetch: (URLRequest) async throws -> BotTransport.Result = BotTransport.data(for:)) async -> [Guild.Channel] {
        struct Directory: Decodable { let channels: [Guild.Channel] }
        let input = server(second: false)
        guard !shortcut, let dest = Destination(input.target), dest.server != "@me",
              var request = Peek.guildRequest(dest, source: input.source) else { return [] }
        request.timeoutInterval = 5
        guard let (data, response) = try? await fetch(request), response.statusCode == 200,
              let directory = try? JSONDecoder().decode(Directory.self, from: data) else { return [] }
        var seen = Set<String>()
        return directory.channels.filter {
            !$0.id.isEmpty && $0.id.utf8.count <= 20 && $0.id.allSatisfy { $0.isASCII && $0.isNumber }
                && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0.id).inserted
        }
    }

    func voice(room legacy: String?, selection: String? = nil, limit: Int) async -> Peek {
        let input = server(second: false)
        guard let room = VoiceSelection.room(selection: selection, legacy: legacy,
                                             server: Destination(input.target)?.server ?? "") else {
            return Peek(name: label, notice: .voiceUnavailable)
        }
        return await Peek.load(input.target, label: label, shortcut: shortcut,
                               source: input.source, favorites: Set(favorites), rowLimit: limit,
                               voiceRoom: room.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func displayLanguage(_ override: DisplayLanguage) -> DisplayLanguage {
        override == .system ? (DisplayLanguage(rawValue: language) ?? .system) : override
    }
}

enum WidgetStore {
    static let group = "group.dev.personal.discordpeek.shared"

    // SideStore may append the team identifier to both groups. Read only this
    // app's group from its provisioning profile and let iOS verify access.
    static func candidates(profile: Data?, bundleID: String?) -> [String] {
        var groups: [String] = []
        if let profile, let start = profile.range(of: Data("<plist".utf8)),
           let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
           let plist = try? PropertyListSerialization.propertyList(
                from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
           let entitlements = plist["Entitlements"] as? [String: Any],
           let names = entitlements["com.apple.security.application-groups"] as? [String] {
            groups = names.filter { $0 == group || $0.hasPrefix(group + ".") }
        }
        if let suffix = bundleID?.split(separator: ".").last,
           suffix.count == 10 && suffix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
            groups.append(group + "." + suffix)
        }
        groups.append(group)
        var seen = Set<String>()
        return groups.filter { seen.insert($0).inserted }
    }

    static let container: (id: String, url: URL)? = {
        #if os(iOS)
        let bundle = Bundle.main
        let data = bundle.url(forResource: "embedded", withExtension: "mobileprovision")
            .flatMap { try? Data(contentsOf: $0) }
        for id in candidates(profile: data, bundleID: bundle.bundleIdentifier) {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return (id, dir)
            }
        }
        #endif
        return nil
    }()

    static var file: URL? { container?.url.appendingPathComponent("widget-settings-v1.json") }

    static func read(from url: URL? = file) -> WidgetSettings? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSettings.self, from: data)
    }

    static func save(_ value: WidgetSettings, to url: URL? = file) -> Bool {
        guard let url else { return false }
        do {
            // Keep names available during startup or an outage, only for current favorites.
            var snapshot = value
            if let previous = read(from: url), previous.source == value.source,
               let cached = previous.names {
                var names = value.names ?? [:]
                for id in value.favorites {
                    guard let old = cached[id] else { continue }
                    names[id] = FavoriteName(display: names[id]?.display ?? old.display,
                                             username: names[id]?.username ?? old.username)
                }
                snapshot.names = names.isEmpty ? nil : names
            }
            let data = try JSONEncoder().encode(snapshot)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: url, options: .atomic)
            #endif
            return true
        } catch { return false }
    }
}

/// A shuffled cycle persists across WidgetKit reloads. A refresh within the
/// same five-minute slot updates the data without jumping to another person.
struct FavoriteRotation: Codable {
    static let interval: TimeInterval = 300
    static let slots = 6
    let ids: [String]
    let start: Date

    // A music refresh inside a slot must not extend the current turn.
    func nextSwitch(after date: Date) -> Date {
        let elapsed = max(0, date.timeIntervalSince(start))
        return start.addingTimeInterval((floor(elapsed / Self.interval) + 1) * Self.interval)
    }

    func upcoming(at date: Date, count: Int = slots) -> [String] {
        guard !ids.isEmpty, count > 0 else { return [] }
        let offset = max(0, Int(date.timeIntervalSince(start) / Self.interval))
        return (0..<count).map { ids[(offset + $0) % ids.count] }
    }

    static func cycle(favorites: [String], online: Set<String>, at date: Date,
                      previous: FavoriteRotation?) -> FavoriteRotation {
        let available = favorites.filter { online.contains($0) }
        let others = favorites.filter { !online.contains($0) }
        if let previous, Set(previous.ids) == Set(favorites),
           previous.ids.count == favorites.count,
           date >= previous.start,
           date.timeIntervalSince(previous.start) < interval * Double(favorites.count),
           Set(previous.ids.prefix(available.count)) == Set(available) {
            return previous
        }
        var order = available.shuffled() + others.shuffled()
        if let last = previous?.upcoming(at: date.addingTimeInterval(-interval), count: 1).first,
           order.first == last, order.count > 1, available.count != 1 {
            order.swapAt(0, 1)
        }
        return FavoriteRotation(ids: order, start: date)
    }
}

extension WidgetSettings {
    // Query the private roster once instead of loading every member's artwork.
    func onlineIDs() async -> Set<String> {
        guard BotConfig.linked(serverSource: serverSource, source: source),
              let dest = Destination(first), dest.server != "@me", !shortcut,
              let url = Profile.endpoint(serverSource)?.appendingPathComponent(dest.server) else { return [] }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        guard let (data, response) = try? await BotTransport.data(for: request),
              response.statusCode == 200,
              let guild = try? JSONDecoder().decode(Guild.self, from: data),
              guild.member_favorites == true else { return [] }
        return Set(guild.members.filter { $0.online && $0.bot != true }.compactMap(\.id))
    }
}

struct ActivityFilter {
    let blocked: Set<String>
    init(_ text: String) {
        blocked = Set(text.components(separatedBy: CharacterSet(charactersIn: ",、，;\n\r")).map(Self.key).filter { !$0.isEmpty })
    }
    static func key(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace }
    }
    func hides(_ name: String) -> Bool { blocked.contains(Self.key(name)) }
    static var current: Self {
        Self(WidgetStore.read()?.excluded ?? UserDefaults.standard.string(forKey: "excludedApps") ?? "")
    }
}
