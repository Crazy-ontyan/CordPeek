import Foundation
import CryptoKit

struct ChannelPosts: Decodable {
    struct Message: Decodable {
        let id, author, text: String
        let timestamp: Double
        let attachment: Bool
        let mentions: [String]
    }
    let guild_id, channel_id, name: String
    let posts: [Message]
    var inbox_member: String? = nil

    func entries(server: ServerRecord, channel: InboxChannel) -> [InboxPost]? {
        guard guild_id == server.guild, channel_id == channel.id, Profile.validID(guild_id),
              Profile.validID(channel_id), posts.count <= 30 else { return nil }
        return posts.compactMap { post in
            guard Profile.validID(post.id), post.timestamp > 0, post.timestamp.isFinite,
                  !server.mentionsOnly || (Profile.validID(server.mentionID) && post.mentions.contains(server.mentionID)),
                  let link = URL(string: "https://discord.com/channels/\(guild_id)/\(channel_id)/\(post.id)") else { return nil }
            return InboxPost(id: post.id, server: server.name, channel: name,
                author: String(post.author.prefix(100)), text: String(post.text.prefix(500)),
                attachment: post.attachment, date: Date(timeIntervalSince1970: post.timestamp), link: link)
        }
    }
}

struct InboxPost: Identifiable, Codable {
    let id, server, channel, author, text: String
    let attachment: Bool
    let date: Date
    let link: URL
    var position: InboxPosition? { InboxPosition(link) }
    func isRead(_ ids: Set<String>, in defaults: UserDefaults = ReadPosts.store) -> Bool {
        ids.contains(id) || position?.isRead(in: defaults) == true
    }

    func body(_ l: DisplayLanguage) -> String {
        if !text.isEmpty { return text }
        return attachment ? l("添付ファイル", "Attachment") : l("Discordで投稿を見る", "View post in Discord")
    }
}

// Discord snowflakes sort numerically. Keep the exact decimal string across processes.
struct InboxPosition {
    let guild, channel, message: String

    init?(_ url: URL) {
        let path = url.pathComponents
        guard url.scheme == "https", url.host == "discord.com", url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil,
              path.count == 5, path[1] == "channels",
              path.dropFirst(2).allSatisfy({ Profile.validID($0) && UInt64($0) != nil }) else { return nil }
        guild = path[2]; channel = path[3]; message = path[4]
    }

    var channelKey: String { "\(guild).\(channel)" }
    var compact: String { "\(channelKey).\(message)" }

    init?(compact: String) {
        let parts = compact.components(separatedBy: ".")
        guard parts.count == 3, parts.allSatisfy({ Profile.validID($0) && UInt64($0) != nil }) else { return nil }
        guild = parts[0]; channel = parts[1]; message = parts[2]
    }

    private var key: String { "inbox.through.v1.\(guild).\(channel)" }
    func isRead(in defaults: UserDefaults = ReadPosts.store) -> Bool {
        guard let last = defaults.string(forKey: key).flatMap(UInt64.init),
              let current = UInt64(message) else { return false }
        return current <= last
    }

    @MainActor func advance(in defaults: UserDefaults = ReadPosts.store) {
        if !isRead(in: defaults) { defaults.set(message, forKey: key) }
    }

    // One cursor per channel, independent of the number of rows visible on screen.
    static func batch(_ posts: [InboxPost]) -> String {
        var latest: [String: InboxPosition] = [:]
        for post in posts {
            guard let position = post.position, position.message == post.id else { continue }
            if let previous = latest[position.channelKey],
               UInt64(previous.message)! >= UInt64(position.message)! { continue }
            latest[position.channelKey] = position
        }
        return latest.values.map(\.compact).sorted().joined(separator: ",")
    }

    @MainActor static func advanceAll(_ batch: String, in defaults: UserDefaults = ReadPosts.store) {
        for item in batch.split(separator: ",") {
            InboxPosition(compact: String(item))?.advance(in: defaults)
        }
    }
}

enum ReadPosts {
    static var store: UserDefaults {
        WidgetStore.container.flatMap { UserDefaults(suiteName: $0.id) } ?? .standard
    }
    static func ids(in defaults: UserDefaults = store) -> Set<String> {
        Set(defaults.stringArray(forKey: "inbox.read.v1") ?? [])
    }
    static func mark(_ values: [String], in defaults: UserDefaults = store) {
        let existing = ids(in: defaults)
        let merged = existing.union(values.filter(Profile.validID))
        guard merged.count > existing.count else { return }
        let result = merged.count <= 5000 ? Array(merged)
            : Array(merged.sorted { (UInt64($0) ?? 0) > (UInt64($1) ?? 0) }.prefix(5000))
        defaults.set(result, forKey: "inbox.read.v1")
    }
}

struct InboxFeed: Codable {
    var posts: [InboxPost] = []
    var failed = 0
    var configured = false
    func unread(_ read: Set<String>, in defaults: UserDefaults = ReadPosts.store) -> [InboxPost] {
        posts.filter { !$0.isRead(read, in: defaults) }
    }
    func emptyText(_ l: DisplayLanguage) -> String {
        if !configured { return l("アプリの受信箱でチャンネルを選択", "Choose channels in CordPeek’s Inbox") }
        if failed > 0 { return l("取得できないチャンネルがあります", "Some channels are unavailable") }
        return l("新着の投稿はありません", "No new posts")
    }

    static func fetch(_ record: ServerRecord, _ channel: InboxChannel) async -> [InboxPost]? {
        guard let base = record.base, Profile.validID(channel.id) else { return nil }
        let url = base.appendingPathComponent("inbox").appendingPathComponent(channel.id)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let route = CloudKeychain.read(base)
        guard route?.member == nil || route?.member?.guild_id == record.guild,
              let (data, http) = try? await BotTransport.send(request, route: route, using: BotTransport.direct),
              http.statusCode == 200,
              data.count < 512 * 1024, let decoded = try? JSONDecoder().decode(ChannelPosts.self, from: data),
              decoded.inbox_member == route?.member?.id
        else { return nil }
        return decoded.entries(server: record, channel: channel)
    }

    static func load(_ servers: [ServerRecord]) async -> Self {
        let targets = servers.filter(\.bot).flatMap { s in s.subscriptions.map { (s, $0) } }
        var feed = Self(configured: !targets.isEmpty)
        await withTaskGroup(of: [InboxPost]?.self) { group in
            var next = targets.makeIterator()
            func enqueue(_ pair: (ServerRecord, InboxChannel)) {
                group.addTask { await fetch(pair.0, pair.1) }
            }
            for _ in 0..<4 { if let pair = next.next() { enqueue(pair) } }
            for await result in group {
                if Task.isCancelled { group.cancelAll(); return }
                if let result { feed.posts += result } else { feed.failed += 1 }
                if let pair = next.next() { enqueue(pair) }
            }
        }
        var seen = Set<String>()
        feed.posts = feed.posts.sorted { $0.date > $1.date }.filter { seen.insert($0.id).inserted }
        return feed
    }
}

/// Only an interaction may reuse a recent feed. Regular timelines and explicit
/// refreshes still check channel permissions and load posts from the service.
struct InboxSnapshot: Codable {
    let feed: InboxFeed
    let fetched: Date
    private let signature: Data
    private static let interactionKey = "inbox.readInteraction.v1"
    static let lifetime: TimeInterval = 300

    static func didRead(at date: Date = .now, in defaults: UserDefaults = ReadPosts.store) {
        defaults.set(date, forKey: interactionKey)
    }

    static func forceRefresh(in defaults: UserDefaults = ReadPosts.store) {
        defaults.removeObject(forKey: interactionKey)
    }

    static var cacheDirectory: URL? {
        WidgetStore.container?.url.appendingPathComponent("Library/Caches/CordPeekInbox", isDirectory: true)
    }

    // Only a digest of the selection is persisted, never the service or member keys.
    private struct Scope: Encodable {
        let record, guild, endpoint, label: String
        let channels: [String]
        let mentionsOnly: Bool
        let mention: String
        let route: CloudRoute?
    }

    static func load(_ records: [ServerRecord], pinned: String?,
                     directory: URL? = cacheDirectory, defaults: UserDefaults = ReadPosts.store,
                     now: Date = .now, route: (URL) -> CloudRoute? = CloudKeychain.read,
                     fetch: ([ServerRecord]) async -> InboxFeed = InboxFeed.load) async -> Self {
        let selected = records.filter { $0.bot && !$0.subscriptions.isEmpty && (pinned == nil || $0.id == pinned) }
        let scopes = selected.map { server in
            Scope(record: server.id, guild: server.guild, endpoint: server.guildAPI, label: server.title,
                  channels: server.subscriptions.map(\.id), mentionsOnly: server.mentionsOnly,
                  mention: server.mentionID, route: server.base.flatMap(route))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let digest = (try? encoder.encode(scopes)).map { Data(SHA256.hash(data: $0)) }
        let slot = SHA256.hash(data: Data((pinned ?? "all").utf8)).map { String(format: "%02x", $0) }.joined()
        let file = directory?.appendingPathComponent(slot)
        let fm = FileManager.default
        guard !selected.isEmpty else {
            if let file { try? fm.removeItem(at: file) }
            return Self(feed: InboxFeed(), fetched: now, signature: Data())
        }
        if let file, let digest, let action = defaults.object(forKey: interactionKey) as? Date,
           (0...20).contains(now.timeIntervalSince(action)),
           let data = try? Data(contentsOf: file),
           let cached = try? JSONDecoder().decode(Self.self, from: data),
           cached.signature == digest, cached.fetched <= action,
           (0..<lifetime).contains(now.timeIntervalSince(cached.fetched)) {
            return cached
        }

        let feed = await fetch(selected)
        let result = Self(feed: feed, fetched: now, signature: digest ?? Data())
        guard let directory, let file, digest != nil, !Task.isCancelled else { return result }
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            for old in try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) {
                if let date = try? old.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   now.timeIntervalSince(date) >= lifetime { try? fm.removeItem(at: old) }
            }
            let data = try JSONEncoder().encode(result)
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: file, options: .atomic)
            #endif
        } catch {
            try? fm.removeItem(at: file)
        }
        return result
    }
}
