import SwiftUI
import WidgetKit

struct InboxPreview: View {
    let l: DisplayLanguage
    let book: ServerBook
    @State private var feed = InboxFeed()
    @State private var fetched = Date()
    var body: some View {
        InboxCard(feed: feed, fetched: fetched, l: l)
            .allowsHitTesting(false)
            .task(id: book.servers) {
                let result = await InboxFeed.load(book.servers)
                guard !Task.isCancelled else { return }
                feed = result; fetched = .now
            }
    }
}

struct InboxScreen: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var feed = InboxFeed()
    @State private var read = ReadPosts.ids()
    @State private var unread = true
    @State private var loading = false
    @State private var generation = 0
    @State private var editing: ServerRecord?
    private struct RefreshKey: Equatable {
        let servers: [ServerRecord]
        let phase: ScenePhase
    }
    private var posts: [InboxPost] { unread ? feed.unread(read) : feed.posts }

    private func mark(_ list: [InboxPost]) {
        ReadPosts.mark(list.map(\.id))
        read = ReadPosts.ids()
        WidgetCenter.shared.reloadTimelines(ofKind: LiveWidgetKind.inbox.rawValue)
    }
    private func refresh() async {
        generation += 1
        let request = generation
        loading = true
        defer { if generation == request { loading = false } }
        let value = await InboxFeed.load(book.servers)
        guard !Task.isCancelled, generation == request else { return }
        read = ReadPosts.ids()
        feed = value
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(book.servers.filter(\.bot)) { server in
                        Button { editing = server } label: {
                            HStack {
                                Label(server.name, systemImage: "number")
                                Spacer()
                                Text(l("\(server.subscriptions.count)件", "\(server.subscriptions.count) selected"))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption)
                            }
                        }
                    }
                    if !book.servers.contains(where: \.bot) {
                        Text(l("設定でBotのサーバーURLを登録してください。", "Add a bot server URL in Settings."))
                    }
                } header: { Text(l("チャンネルを選択", "Choose channels")) }
                  footer: { Text(l("各チャンネルの最新30件が対象です。既読はこの端末のCordPeekでのみ有効です。",
                                   "Shows the last 30 posts per channel. Read status is local to CordPeek on this device.")) }
                Section {
                    Picker(l("表示", "Show"), selection: $unread) {
                        Text(l("未読", "Unread")).tag(true)
                        Text(l("すべて", "All")).tag(false)
                    }.pickerStyle(.segmented)
                    if loading { ProgressView() }
                    if !loading && (posts.isEmpty || feed.failed > 0) { Text(feed.emptyText(l)).foregroundStyle(.secondary) }
                    ForEach(posts) { post in
                        HStack {
                            Link(destination: post.link) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(verbatim: "\(post.server)  ·  #\(post.channel)").font(.caption).foregroundStyle(Ink.quiet)
                                    HStack {
                                        Text(verbatim: post.author).font(.headline).lineLimit(1)
                                        Spacer()
                                        Text(post.date, style: .relative).font(.caption).foregroundStyle(Ink.quiet)
                                    }
                                    Text(verbatim: post.body(l)).lineLimit(6)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                            if !read.contains(post.id) {
                                Button { mark([post]) } label: {
                                    Image(systemName: "checkmark.circle").font(.title2).frame(width: 44, height: 44)
                                }.buttonStyle(.borderless).accessibilityLabel(l("既読にする", "Mark as read"))
                            }
                        }
                    }
                }
            }.navigationTitle(l("受信箱", "Inbox"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("閉じる", "Close")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(l("すべて既読", "Mark all read")) { mark(feed.posts) }.disabled(feed.unread(read).isEmpty)
                    }
                }
                .refreshable { await refresh() }
                .onChange(of: book.servers) { _, _ in feed = InboxFeed() }
                .task(id: RefreshKey(servers: book.servers, phase: phase)) {
                    guard phase == .active else { return }
                    while !Task.isCancelled {
                        await refresh()
                        do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    }
                }
                .onChange(of: phase) { _, value in if value == .active { read = ReadPosts.ids() } }
                .sheet(item: $editing) { record in
                    InboxChannels(l: l, record: record) { book.update($0) }
                }
        }
    }
}

private struct InboxChannels: View {
    let l: DisplayLanguage
    @State var record: ServerRecord
    let save: (ServerRecord) -> Void
    @State private var channels: [InboxChannel]?
    @State private var error = ""
    @State private var members: [Guild.Member] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(l("自分へのメンションのみ", "Only mentions of me"), isOn: $record.mentionsOnly)
                    if record.mentionsOnly {
                        Picker(l("自分のアカウント", "My account"), selection: $record.mentionID) {
                            Text(l("選択してください", "Select account")).tag("")
                            ForEach(members, id: \.id) { member in
                                if let id = member.id { Text((member.username ?? "—") + " · …" + id.suffix(4)).tag(id) }
                            }
                        }
                        TextField(l("自分のユーザーID", "My user ID"), text: $record.mentionID).keyboardType(.numberPad)
                    }
                } footer: { Text(l("ユーザー宛ての直接メンションで絞り込みます。", "Filters for direct user mentions.")) }
                Section {
                    if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
                    if channels == nil && error.isEmpty { ProgressView() }
                    ForEach(record.channelChoices(channels)) { channel in
                        let unavailable = channels?.contains { $0.id == channel.id } == false
                        Toggle("# " + channel.name + (unavailable ? l("（利用不可）", " (unavailable)") : ""), isOn: Binding(get: {
                            record.subscriptions.contains { $0.id == channel.id }
                        }, set: { enabled in
                            record.subscriptions.removeAll { $0.id == channel.id }
                            if enabled { record.subscriptions.append(channel) }
                        }))
                    }
                } header: { Text(l("投稿を受信", "Show posts from")) }
                  footer: { Text(l("Botと全員が閲覧できるチャンネルのみ表示します。選んだチャンネルの投稿はウィジェットにも表示されます。",
                                   "Only channels readable by the bot and everyone are listed. Selected posts may appear in widgets.")) }
            }.navigationTitle(record.name).navigationBarTitleDisplayMode(.inline)
                .task {
                    guard let base = record.base else { return }
                    do {
                        let config = try await BotConfig.check(base, route: CloudKeychain.read(base))
                        guard config.guild_id == record.guild else { throw BotConfig.Failure.incompatible }
                        let valid = config.inbox_channels?.filter { Profile.validID($0.id) } ?? []
                        channels = valid
                        if valid.isEmpty {
                            error = l("利用可能なチャンネルがありません。Botの受信設定と権限を確認してください。",
                                      "No channels available. Check bot inbox settings and permissions.")
                        }
                        record.subscriptions = record.subscriptions.map { saved in
                            valid.first { $0.id == saved.id } ?? saved
                        }
                        members = await record.load().members.filter { $0.bot == false && $0.id != nil }
                    } catch {
                        self.error = l("取得できません。接続を確認してください。", "Could not load channels. Check the connection.")
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("キャンセル", "Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(l("保存", "Save")) { save(record); dismiss() }
                            .disabled(record.mentionsOnly && !Profile.validID(record.mentionID))
                    }
                }
        }
    }
}
