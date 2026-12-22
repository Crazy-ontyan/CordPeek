import Foundation

struct ChannelPosts: Decodable {
    struct Message: Decodable {
        let id, author, text: String
        let timestamp: Double
        let attachment: Bool
        let mentions: [String]
    }
    let guild_id, channel_id, name: String
    let posts: [Message]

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

struct InboxPost: Identifiable {
    let id, server, channel, author, text: String
    let attachment: Bool
    let date: Date
    let link: URL
    func body(_ l: DisplayLanguage) -> String {
        if !text.isEmpty { return text }
        return attachment ? l("添付ファイル", "Attachment") : l("Discordで投稿を見る", "View post in Discord")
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
        defaults.set(Array(merged.sorted { (UInt64($0) ?? 0) > (UInt64($1) ?? 0) }.prefix(5000)),
                     forKey: "inbox.read.v1")
    }
}

struct InboxFeed {
    var posts: [InboxPost] = []
    var failed = 0
    var configured = false
    func unread(_ read: Set<String>) -> [InboxPost] { posts.filter { !read.contains($0.id) } }
    func emptyText(_ l: DisplayLanguage) -> String {
        if !configured { return l("アプリの受信箱でチャンネルを選択", "Choose channels in CordPeek’s Inbox") }
        if failed > 0 { return l("取得できないチャンネルがあります", "Some channels are unavailable") }
        return l("新着の投稿はありません", "No new posts")
    }

    static func fetch(_ record: ServerRecord, _ channel: InboxChannel) async -> [InboxPost]? {
        guard let base = record.base, Profile.validID(channel.id) else { return nil }
        let url = base.appendingPathComponent("inbox").appendingPathComponent(channel.id)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        guard let (data, http) = try? await BotTransport.data(for: request), http.statusCode == 200,
              data.count < 512 * 1024, let decoded = try? JSONDecoder().decode(ChannelPosts.self, from: data)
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
