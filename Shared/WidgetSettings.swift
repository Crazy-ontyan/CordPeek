import Foundation

/// An atomic snapshot keeps IDs paired with their intended API during edits.
struct WidgetSettings: Codable, Equatable {
    let favorites: [String]
    let source: String
    let first, second, serverSource: String
    let label, filter: String
    let shortcut: Bool
    let language: String

    func activity(large: Bool, position: Int) -> WidgetInput {
        let width = large ? ActivityList.limit : 1
        let slot = position > 0 && position <= (favorites.count + width - 1) / width ? position - 1 : 0
        let selected = favorites.dropFirst(slot * width).prefix(width).joined(separator: ",")
        return WidgetInput(selected, fallback: source)
    }

    func server(second useSecond: Bool) -> WidgetInput {
        useSecond ? WidgetInput(second) : WidgetInput(first, fallback: serverSource)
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

    static let file: URL? = {
        #if os(iOS)
        let bundle = Bundle.main
        let data = bundle.url(forResource: "embedded", withExtension: "mobileprovision")
            .flatMap { try? Data(contentsOf: $0) }
        for id in candidates(profile: data, bundleID: bundle.bundleIdentifier) {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return dir.appendingPathComponent("widget-settings-v1.json")
            }
        }
        #endif
        return nil
    }()

    static func read(from url: URL? = file) -> WidgetSettings? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSettings.self, from: data)
    }

    static func save(_ value: WidgetSettings, to url: URL? = file) -> Bool {
        guard let url else { return false }
        do {
            let data = try JSONEncoder().encode(value)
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
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let guild = try? JSONDecoder().decode(Guild.self, from: data),
              guild.member_favorites == true else { return [] }
        return Set(guild.members.filter { $0.online && $0.bot != true }.compactMap(\.id))
    }
}
