import SwiftUI

struct SourcePicker: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook

    var body: some View {
        Picker(l("アクティビティの取得先", "Activity source"), selection: $book.activity) {
            Text("Lanyard").tag("")
            if !book.legacyAPI.isEmpty { Text(l("以前のAPI", "Previous API")).tag("legacy") }
            ForEach(book.servers.filter(\.bot)) { server in Text(server.name).tag(server.id) }
        }.pickerStyle(.menu)
    }
}

struct LanyardEditor: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook
    var legacy = false
    @Environment(\.dismiss) private var dismiss
    @State private var ids = ""
    private var entries: [String] { ActivityList.ids(ids) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(l("DiscordユーザーID", "Discord user IDs"), text: $ids, axis: .vertical)
                        .keyboardType(.numbersAndPunctuation).lineLimit(3...10)
                } footer: {
                    Text(legacy ? l("以前のAPIに送信するIDです。", "IDs sent to the previous API.") :
                        l("Lanyardで公開している人のIDを改行かカンマで区切ります。サーバーのお気に入りとは別に保存されます。",
                          "Separate IDs of Lanyard users with commas or new lines. Server favorites are kept separate."))
                }
                if !entries.allSatisfy(Profile.validID) {
                    Text(l("15〜20桁の数字で入力してください。", "Enter 15–20 digits for each ID.")).foregroundStyle(.red)
                }
                if legacy {
                    Button(l("以前のAPIを削除", "Remove previous API"), role: .destructive) {
                        book.legacyIDs = []; book.legacyAPI = ""
                        if book.activity == "legacy" { book.activity = "" }
                        dismiss()
                    }
                }
            }.navigationTitle(legacy ? "API" : "Lanyard")
                .onAppear { ids = (legacy ? book.legacyIDs : book.lanyard).joined(separator: "\n") }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("キャンセル", "Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(l("保存", "Save")) {
                            book.setFavorites(entries, server: legacy ? "legacy" : "")
                            dismiss()
                        }.disabled(!entries.allSatisfy(Profile.validID))
                    }
                }
        }
    }
}

struct ServerManager: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook
    @State private var adding = false
    @State private var editing: ServerRecord?
    @State private var removing: ServerRecord?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { adding = true } label: { Label(Editor.add.title(l), systemImage: "plus") }
                    ForEach(book.servers) { server in
                        Button { editing = server } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(server.name).foregroundStyle(.primary)
                                    Text(server.bot ? l("Bot · お気に入り \(server.favorites.count)人", "Bot · \(server.favorites.count) favorites") :
                                        l("Discord公開ウィジェット", "Discord public widget")).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if book.selected == server.id { Image(systemName: "checkmark.circle.fill") }
                                Image(systemName: "chevron.right").font(.caption)
                            }
                        }.swipeActions {
                            Button(role: .destructive) { removing = server } label: { Label(l("削除", "Delete"), systemImage: "trash") }
                        }
                    }.onMove { book.servers.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text(l("タップして編集や切り替え、左にスワイプして削除できます。", "Tap to edit or switch. Swipe left to remove."))
                }
            }.navigationTitle(Editor.servers.title(l)).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("閉じる", "Close")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { EditButton() }
                }
                .sheet(isPresented: $adding) { BotSetup(l: l, book: $book) }
                .sheet(item: $editing) { server in BotSetup(l: l, book: $book, existing: server) }
                .alert(l("サーバーを削除しますか？", "Remove this server?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { record in
                    Button(l("削除", "Remove"), role: .destructive) {
                        book.remove(record.id)
                        if let base = record.base, !book.servers.contains(where: { $0.base == base }) {
                            _ = CloudKeychain.save(nil, for: base)
                        }
                    }
                    Button(l("キャンセル", "Cancel"), role: .cancel) {}
                } message: { record in
                    Text(l("\(record.name) のお気に入りと受信設定も削除されます。", "This also removes favorites and inbox settings for \(record.name)."))
                }
        }
    }
}

struct BotSetup: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook
    var existing: ServerRecord?
    @State private var address = ""
    @State private var choices: [JoinedServer] = []
    @State private var selected: JoinedServer?

    private var connections: [ServerRecord] {
        var seen = Set<String>()
        return book.servers.filter { $0.bot && seen.insert($0.displayURL).inserted }
    }

    private func use(_ url: String) {
        address = url
        selected = nil
        choices = []
        error = ""
        task = Task { await save() }
    }
    @State private var redeemed: (url: String, route: CloudRoute)?
    @State private var title = ""
    @State private var filter = ""
    @State private var shortcut = false
    @State private var busy = false
    @State private var error = ""
    @State private var task: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    private func store(_ record: ServerRecord) {
        book.selectServer(record)
        dismiss()
    }

    @MainActor private func save() async {
        busy = true
        defer { busy = false }
        error = ""
        var record = existing ?? ServerRecord(target: "", title: "")
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.filter = filter
        record.shortcut = shortcut
        if let existing, existing.displayURL == address {
            store(record)
            return
        }
        do {
            var credential: CloudRoute?
            if let target = ServerRecord.publicTarget(address) {
                record.target = target
                record.guildAPI = ""
                if !shortcut {
                    let peek = await Peek.load(target, label: "", shortcut: false)
                    guard peek.notice == nil else {
                        error = l("公開ウィジェットを確認できません。URLとサーバー設定を確認してください。",
                                  "Check the URL and make sure the server’s public widget is enabled.")
                        return
                    }
                    if record.title.isEmpty { record.title = peek.name }
                }
            } else if let link = Registration(address), link.base.host != "discord.com" {
                if link.invite != nil {
                    // A retry after a config timeout must not redeem the same single-use URL twice.
                    if let redeemed, redeemed.url == address {
                        credential = redeemed.route
                    } else {
                        let route = try await BotTransport.enroll(link)
                        redeemed = (address, route)
                        credential = route
                    }
                }
                // Reuse this device’s pairing, never another server’s personal identity.
                if credential == nil {
                    let stored = connections.first { $0.displayURL == link.origin }?.base
                    credential = CloudKeychain.read(link.base) ?? stored.flatMap { CloudKeychain.read($0) }
                }
                credential?.member = nil
                var base = existing?.base ?? link.base
                if let existing, existing.displayURL != link.origin {
                    error = l("別の接続先は新しいサーバーとして追加してください。", "Add a different connection as a new server.")
                    return
                }
                if existing == nil {
                    if selected == nil {
                        let directory = try await JoinedServer.list(link.base, route: credential)
                        try Task.checkCancellation()
                        if !directory.isEmpty {
                            let added = Set(book.servers.filter(\.bot).map(\.guild))
                            let available = directory.filter { !added.contains($0.id) }
                            guard !available.isEmpty else {
                                error = l("このBotのサーバーはすべて登録済みです。", "All servers on this bot are already added.")
                                return
                            }
                            if directory.count > 1 || !available[0].primary {
                                choices = available
                                return
                            }
                            selected = available[0]
                        }
                    }
                    if let selected { base = selected.base(link.base) }
                }
                let guildAPI = base.appendingPathComponent("guilds").absoluteString
                if book.servers.contains(where: { $0.id != record.id && $0.guildAPI == guildAPI }) {
                    error = l("登録済みです。サーバー管理から編集してください。", "Already registered. Edit it in Manage Servers.")
                    return
                }
                let config = try await BotConfig.check(base, route: credential)
                guard selected == nil || selected?.id == config.guild_id else { throw BotConfig.Failure.incompatible }
                if let grant = CloudKeychain.read(base)?.member, grant.guild_id == config.guild_id {
                    credential?.member = grant
                }
                record.target = config.guild_id
                record.guildAPI = guildAPI
                record.shortcut = false
                if existing == nil { record.favorites = config.user_ids }
                if record.title.isEmpty { record.title = config.name }
            } else {
                error = l("サーバーのHTTPS URLかDiscordのチャンネルリンクを入力してください。",
                          "Enter a server HTTPS URL or a Discord channel link.")
                return
            }
            try Task.checkCancellation()
            if let existing, existing.guild != record.guild || existing.bot != record.bot ||
                (existing.bot && existing.base != record.base) {
                error = l("別の接続先は新しいサーバーとして追加してください。", "Add a different connection as a new server.")
                return
            }
            if book.servers.contains(where: { $0.id != record.id && $0.guild == record.guild && $0.bot == record.bot }) {
                error = l("登録済みです。サーバー管理から編集してください。", "Already registered. Edit it in Manage Servers.")
                return
            }
            if let credential, let base = record.base, !CloudKeychain.save(credential, for: base) {
                error = l("共有キーチェーンに保存できません。署名を確認してください。", "Check signing for shared keychain access.")
                return
            }
            store(record)
        } catch BotTransport.Failure.unauthorized, BotTransport.Failure.pairing {
            error = l("新しい登録用URLが必要です。有効期限と使用状況を確認してください。",
                      "Use a fresh registration URL. It may have expired or already been used.")
        } catch {
            self.error = l("接続できません。URLとBotの稼働状況を確認してください。",
                           "Unable to connect. Check the URL and bot availability.")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if existing == nil && !connections.isEmpty && choices.isEmpty {
                    Section(l("登録済みのBotから追加", "Add from a paired bot")) {
                        ForEach(connections) { server in
                            Button { use(server.displayURL) } label: {
                                Label(server.name, systemImage: "server.rack")
                            }
                        }
                    }
                }
                if !choices.isEmpty {
                    Section(l("追加するサーバー", "Choose a server")) {
                        ForEach(choices) { candidate in
                            Button {
                                selected = candidate
                                task = Task { await save() }
                            } label: {
                                HStack {
                                    Text(verbatim: candidate.name)
                                    Spacer()
                                    if choices.filter({ $0.name == candidate.name }).count > 1 {
                                        Text("…\(String(candidate.id.suffix(5)))").foregroundStyle(.secondary)
                                    }
                                    Image(systemName: "plus.circle")
                                }
                            }
                        }
                    }
                }
                Section {
                    TextField("https://…", text: $address).keyboardType(.URL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                        .onChange(of: address) { _, _ in
                            if !busy { selected = nil; choices = []; error = "" }
                        }
                } header: { Text(l("サーバーURL", "Server URL")) } footer: {
                    Text(l("管理者発行の登録用URL、BotのHTTPS URL、またはDiscordのチャンネルリンクを貼り付けます。Botトークンは入力しないでください。",
                           "Paste a registration URL, bot HTTPS URL or Discord channel link. Never enter a bot token."))
                }
                Section {
                    TextField(l("表示名（任意）", "Display name (optional)"), text: $title)
                    TextField(l("ウィジェットの名前フィルター", "Widget name filter"), text: $filter)
                    if ServerRecord.publicTarget(address) != nil {
                        Toggle(l("ショートカットのみ", "Shortcut only"), isOn: $shortcut)
                    }
                }
                if busy { ProgressView(l("接続確認中", "Checking connection")) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.disabled(busy)
                .navigationTitle(existing == nil ? Editor.add.title(l) : l("サーバーを編集", "Edit server"))
                .navigationBarTitleDisplayMode(.inline)
                .onAppear {
                    guard let existing else { return }
                    address = existing.displayURL; title = existing.title; filter = existing.filter; shortcut = existing.shortcut
                }
                .onDisappear { task?.cancel() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(l("キャンセル", "Cancel")) { task?.cancel(); dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(existing == nil ? l("追加", "Add") : l("保存して選択", "Save & select")) {
                            task = Task { await save() }
                        }.disabled(address.isEmpty || busy || !choices.isEmpty)
                    }
                }
        }
    }
}
