import Foundation
import ImageIO

struct Destination {
    let server: String
    let url: URL

    init?(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        func valid(_ id: String) -> Bool {
            (15...20).contains(id.count) && id.allSatisfy { $0.isASCII && $0.isNumber }
        }
        var path = text
        if !valid(text) {
            guard let link = URLComponents(string: text), link.scheme == "https",
                  link.host == "discord.com" else { return nil }
            let parts = link.path.split(separator: "/").map(String.init)
            guard (3...4).contains(parts.count), parts[0] == "channels",
                  parts[1] == "@me" || valid(parts[1]), valid(parts[2]),
                  parts.count == 3 || valid(parts[3]) else { return nil }
            path = parts[1] + "/" + parts[2]
        }
        guard let target = URL(string: "https://discord.com/channels/" + path) else { return nil }
        server = String(path.prefix { $0 != "/" })
        url = target
    }
}


struct Guild: Decodable {
    struct Channel: Decodable { let id, name: String }
    struct Member: Decodable {
        struct Game: Decodable { let name: String? }
        let channel_id, avatar_url, username, status: String?
        let game: Game?
        var id: String? = nil
        var bot: Bool? = nil

        var rank: Int {
            (bot == true ? 2 : 0) + (status == "offline" ? 1 : 0)
        }
    }
    let name: String
    let partial: Bool?
    let presence_count: Int
    let channels: [Channel]
    let members: [Member]
    var member_favorites: Bool? = nil

    func roster(matching filter: String) -> [Member] {
        let search = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return members.filter { search.isEmpty || ($0.username ?? "").localizedCaseInsensitiveContains(search) }
            .sorted {
                if $0.rank != $1.rank { return $0.rank < $1.rank }
                return ($0.username ?? "").localizedCaseInsensitiveCompare($1.username ?? "") == .orderedAscending
            }
    }
}

enum Notice {
    case invalid, shortcut, unavailable, failed, limited, missing, disconnected, setup
    func title(_ l: DisplayLanguage) -> String {
        switch self {
        case .setup: return l("長押しして設定", "Hold to set up")
        case .missing: return l("Botの対象IDを確認", "Check configured IDs")
        case .disconnected: return l("Botの接続を確認", "Check bot connection")
        case .invalid: return l("リンクを確認", "Check link")
        case .shortcut: return l("開く", "Open")
        case .unavailable: return l("公開設定を確認", "Check server settings")
        case .failed: return l("取得できません", "Unavailable")
        case .limited: return l("時間をおいて再試行", "Try again later")
        }
    }
}

struct Peek {
    var name: String
    var online = 0
    var voice = 0
    var room: String? = nil
    var partial = false
    var notice: Notice? = nil
    var url: URL? = nil
    var revision: String? = nil
    var supportsFavorites = false
    var demo = false
    var rows: [Guild.Member] = []
    var faces: [Int: CGImage] = [:]
    var channels: [Guild.Channel] = []
    var members: [Guild.Member] = []
    var voiceURL: URL? = nil
    var voiceFaces: [Int: CGImage] = [:]
    static let sample = Peek(name: "Megabox", online: 5, voice: 5, room: "Game_chat_1", demo: true)
    static var rosterDemo: Peek {
        var value = sample
        value.rows = ["Sora", "Alex", "Mio", "Ren", "Haru"].enumerated().map { i, name in
            Guild.Member(channel_id: i < 3 ? "1" : nil, avatar_url: nil, username: name,
                         status: i == 3 ? "idle" : "online", game: i == 0 ? .init(name: "Minecraft") : nil)
        }
        value.members = value.rows
        value.channels = [.init(id: "1", name: "Game_chat_1"), .init(id: "2", name: "Lounge")]
        value.voice = 3
        return value
    }
    static let second = Peek(name: "Studio", online: 10, demo: true)

    static func make(_ guild: Guild, title: String, url: URL) -> Peek {
        let counts = Dictionary(grouping: guild.members.compactMap(\.channel_id), by: { $0 })
        let active = guild.channels.filter { counts[$0.id] != nil }
        let selected = active.first { $0.id == url.lastPathComponent } ??
            active.max { (counts[$0.id]?.count ?? 0) < (counts[$1.id]?.count ?? 0) }
        let count = selected.flatMap { counts[$0.id]?.count } ?? 0
        let base = url.pathComponents.count == 4 ? url.deletingLastPathComponent() : url
        let target = selected.map { base.appendingPathComponent($0.id) }
        return Peek(name: title.isEmpty ? guild.name : title, online: guild.presence_count,
                    voice: count, room: selected?.name,
                    partial: guild.partial ?? (guild.members.count >= 100 || guild.presence_count > guild.members.count),
                    url: target ?? url, channels: active + guild.channels.filter { counts[$0.id] == nil }, members: guild.members, voiceURL: target)
    }

    static func avatar(_ raw: String?) async -> CGImage? {
        guard let raw, let link = URL(string: raw), link.host == "cdn.discordapp.com" else { return nil }
        return await thumbnail(link)
    }

    private static let thumbnails: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 6 * 1024 * 1024
        return cache
    }()

    static func thumbnail(_ link: URL?) async -> CGImage? {
        guard let link, link.scheme == "https", let host = link.host,
              ["cdn.discordapp.com", "media.discordapp.net", "i.scdn.co"].contains(host),
              link.user == nil, link.password == nil else { return nil }
        let key = link.absoluteString as NSString
        if let image = thumbnails.object(forKey: key) { return image }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: link, timeoutInterval: 3)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 5 * 1024 * 1024 else { return nil }
        guard let image = decodeThumbnail(data) else { return nil }
        thumbnails.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    static func decodeThumbnail(_ bytes: Data) -> CGImage? {
        guard !bytes.isEmpty,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 128]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func load(_ input: String, label: String, shortcut: Bool, voiceMode: Bool = false, roster: Bool = false, filter: String = "", source: String = "") async -> Peek {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Peek(name: "CordPeek", notice: .setup) }
        guard let dest = Destination(input) else { return Peek(name: "Discord", notice: .invalid) }
        let title = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = title.isEmpty ? "Discord" : title
        if shortcut || dest.server == "@me" {
            return Peek(name: fallback, notice: .shortcut, url: dest.url)
        }
        let endpoint: URL
        if source.isEmpty {
            endpoint = URL(string: "https://discord.com/api/v10/guilds/\(dest.server)/widget.json")!
        } else {
            guard let base = Profile.endpoint(source), !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return Peek(name: fallback, notice: .invalid) }
            endpoint = base.appendingPathComponent(dest.server)
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let notice: Notice
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200:
                let guild = try JSONDecoder().decode(Guild.self, from: data)
                var item = make(guild, title: title, url: dest.url)
                item.supportsFavorites = !source.isEmpty && guild.member_favorites == true
                item.revision = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-CordPeek-Revision")
                if !voiceMode { item.url = dest.url }
                var people = voiceMode ? guild.members.filter { $0.channel_id == item.voiceURL?.lastPathComponent && $0.channel_id != nil } : guild.members
                if !voiceMode && !roster { people.removeAll { $0.status == "offline" || $0.bot == true } }
                if roster {
                    people = guild.roster(matching: filter)
                    item.rows = people
                    item.members = filter.isEmpty ? people : guild.roster(matching: "")
                }
                await withTaskGroup(of: (Int, CGImage?).self) { group in
                    for (index, member) in people.prefix((voiceMode || roster) ? 5 : 3).enumerated() {
                        group.addTask { (index, await avatar(member.avatar_url)) }
                    }
                    for await (index, face) in group { item.faces[index] = face }
                }
                if roster, let roomID = item.voiceURL?.lastPathComponent {
                    let speakers = guild.members.filter { $0.channel_id == roomID }.prefix(5)
                    for (i, member) in speakers.enumerated() {
                        if let raw = member.avatar_url, let index = item.rows.firstIndex(where: { $0.avatar_url == raw }) {
                            item.voiceFaces[i] = item.faces[index]
                        }
                    }
                }
                return item
            case 403, 404: notice = source.isEmpty ? .unavailable : .missing
            case 503: notice = .disconnected
            case 429: notice = .limited
            default: notice = .failed
            }
            return Peek(name: fallback, notice: notice, url: dest.url)
        } catch {
            return Peek(name: fallback, notice: .failed, url: dest.url)
        }
    }
}
