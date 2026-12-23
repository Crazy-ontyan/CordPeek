import SwiftUI
import WidgetKit

struct InboxPreview: View {
    let l: DisplayLanguage
    let book: ServerBook
    var limit = 3
    @State private var feed = InboxFeed()
    @State private var fetched = Date()
    var body: some View {
        InboxCard(feed: feed, fetched: fetched, l: l, limit: limit)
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
    @Environment(\.openURL) private var openURL
    @State private var read = ReadPosts.ids()
    @State private var readRevision = 0
    @State private var unread = true
    @State private var loading = false
    @State private var generation = 0
    @State private var editing: ServerRecord?
    private struct RefreshKey: Equatable {
        let servers: [ServerRecord]
        let phase: ScenePhase
    }
    private var posts: [InboxPost] {
        // A channel cursor can change without adding individual read IDs.
        _ = readRevision
        return unread ? feed.unread(read) : feed.posts
    }

    private func updateReadState() {
        InboxSnapshot.didRead()
        read = ReadPosts.ids()
        readRevision += 1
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
                  footer: { Text(l("各チャンネルの最新30件を表示します。投稿をタップすると、同じチャンネルでその投稿までが既読になります。既読はこの端末のCordPeekだけに反映されます。",
                                   "Shows the latest 30 posts per channel. Opening a post marks that channel as read through that post in CordPeek on this device.")) }
                Section {
                    Picker(l("表示", "Show"), selection: $unread) {
                        Text(l("未読", "Unread")).tag(true)
                        Text(l("すべて", "All")).tag(false)
                    }.pickerStyle(.segmented)
                    if loading { ProgressView() }
                    if !loading && (posts.isEmpty || feed.failed > 0) { Text(feed.emptyText(l)).foregroundStyle(.secondary) }
                    ForEach(posts) { post in
                        HStack {
                            Button {
                                post.position?.advance()
                                updateReadState()
                                openURL(post.link)
                            } label: {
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
                            if !post.isRead(read) {
                                Button { ReadPosts.mark([post.id]); updateReadState() } label: {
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
                        Button(l("すべて既読", "Mark all read")) {
                            InboxPosition.advanceAll(InboxPosition.batch(feed.posts))
                            updateReadState()
                        }.disabled(feed.unread(read).isEmpty)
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
                .onChange(of: phase) { _, value in if value == .active { read = ReadPosts.ids(); readRevision += 1 } }
                .sheet(item: $editing) { record in
                    InboxChannels(l: l, record: record, linked: { value in
                        book.update(value)
                        feed = InboxFeed()
                        WidgetCenter.shared.reloadTimelines(ofKind: LiveWidgetKind.inbox.rawValue)
                        Task { await refresh() }
                    }, save: { book.update($0) })
                }
        }
    }
}

private struct InboxChannels: View {
    let l: DisplayLanguage
    @State var record: ServerRecord
    let linked: (ServerRecord) -> Void
    let save: (ServerRecord) -> Void
    @State private var channels: [InboxChannel]?
    @State private var error = ""
    @State private var members: [Guild.Member] = []
    @State private var code = ""
    @State private var query = ""
    private var visibleChannels: [InboxChannel] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return record.channelChoices(channels).filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
        }
    }
    @State private var linkedID: String?
    @State private var canLink = false
    @State private var working = false
    @State private var linkError = ""
    @Environment(\.dismiss) private var dismiss

    @MainActor private func refreshChoices() async {
        guard let base = record.base else { return }
        let route = CloudKeychain.read(base)
        linkedID = route?.member?.id
        canLink = linkedID != nil
        error = ""
        channels = nil
        do {
            let config = try await BotConfig.check(base, route: route)
            guard config.guild_id == record.guild else { throw BotConfig.Failure.incompatible }
            let valid = config.inbox_channels?.filter { Profile.validID($0.id) } ?? []
            channels = valid
            canLink = route != nil && (config.inbox_link == true || linkedID != nil)
            if valid.isEmpty {
                error = l("利用可能なチャンネルがありません。Botの受信設定と権限を確認してください。",
                          "No channels available. Check bot inbox settings and permissions.")
            }
            record.subscriptions = record.subscriptions.map { saved in
                valid.first { $0.id == saved.id } ?? saved
            }
            if let linkedID { record.mentionID = linkedID }
        } catch BotTransport.Failure.unauthorized where linkedID != nil {
            linkedID = nil
            self.error = l("連携が無効です。新しいコードで本人確認してください。",
                      "Link expired. Verify again with a new code.")
        } catch {
            self.error = l("取得できません。接続を確認してください。", "Could not load channels. Check the connection.")
        }
    }

    @MainActor private func verify() async {
        guard !working, let base = record.base, let route = CloudKeychain.read(base) else { return }
        working = true
        defer { working = false }
        linkError = ""
        do {
            let updated = try await BotTransport.verifyMember(code, base: base, guild: record.guild, route: route)
            guard let member = updated.member, CloudKeychain.save(updated, for: base) else {
                linkError = l("共有キーチェーンに保存できません。署名を確認してください。", "Check signing for shared keychain access.")
                return
            }
            code = ""
            if let previous = route.member, previous.id != member.id { record.subscriptions = [] }
            record.mentionID = member.id
            linkedID = member.id
            linked(record)
            await refreshChoices()
        } catch {
            linkError = l("連携できません。接続先を確認し、/cordpeek で新しいコードを発行してください。",
                          "Check the server and request a new code with /cordpeek.")
        }
    }

    @ViewBuilder private var identity: some View {
        if canLink {
            Section {
                if let linkedID {
                    Label(l("連携済み · …\(linkedID.suffix(4))", "Linked · …\(linkedID.suffix(4))"), systemImage: "person.crop.circle.badge.checkmark")
                }
                SecureField(l("連携コード", "Link code"), text: $code)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(l("この端末を連携", "Link this device")) { Task { await verify() } }
                    .disabled(working || BotTransport.linkCode(code) == nil)
                if working { ProgressView() }
                if !linkError.isEmpty { Text(linkError).foregroundStyle(.red) }
            } header: { Text(l("本人確認", "Verify account")) }
              footer: {
                Text(l("このサーバーのDiscordで /cordpeek を実行し、自分だけに表示されるコードを貼り付けてください。連携はすぐに有効になり、以前の端末の連携を置き換えます。解除は /cordpeek unlink:True で行えます。",
                       "Run /cordpeek in this Discord server and paste your private code. Linking takes effect immediately and replaces your previous device. Revoke with /cordpeek unlink:True."))
              }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                identity
                Section {
                    Toggle(l("自分へのメンションのみ", "Only mentions of me"), isOn: $record.mentionsOnly)
                    if record.mentionsOnly && linkedID == nil {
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
                    if let channels, !channels.isEmpty {
                        TextField(l("チャンネルを検索", "Search channels"), text: $query)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        if query.isEmpty {
                            Button(l("すべて選択", "Select all")) { record.subscriptions = channels }
                            Button(l("すべて解除", "Deselect all")) { record.subscriptions = [] }
                        }
                        if visibleChannels.isEmpty {
                            Text(l("該当するチャンネルがありません", "No matching channels")).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(visibleChannels) { channel in
                        let unavailable = channels?.contains { $0.id == channel.id } == false
                        Toggle("# " + channel.name + (unavailable ? l("（利用不可）", " (unavailable)") : ""), isOn: Binding(get: {
                            record.subscriptions.contains { $0.id == channel.id }
                        }, set: { enabled in
                            record.subscriptions.removeAll { $0.id == channel.id }
                            if enabled { record.subscriptions.append(channel) }
                        }))
                    }
                } header: { Text(l("投稿を受信", "Show posts from")) }
                  footer: { Text(l("本人確認後は自分とBotが履歴を読めるチャンネルが対象です。連携前は全員に公開されたチャンネルのみです。投稿はウィジェットにも表示されます。",
                                   "Verify to include channels where both you and the bot can read history. Before linking, only public channels are available. Posts may appear in widgets.")) }
            }.navigationTitle(record.name).navigationBarTitleDisplayMode(.inline)
                .disabled(working)
                .interactiveDismissDisabled(working)
                .task {
                    await refreshChoices()
                    if linkedID == nil {
                        members = await record.load().members.filter { $0.bot == false && $0.id != nil }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("キャンセル", "Cancel")) { dismiss() }.disabled(working) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(l("保存", "Save")) { save(record); dismiss() }
                            .disabled(working || (record.mentionsOnly && !Profile.validID(record.mentionID)))
                    }
                }
        }
    }
}
