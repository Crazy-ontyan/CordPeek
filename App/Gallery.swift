import SwiftUI
import UIKit

struct Gallery: View {
    @EnvironmentObject private var library: Library
    @AppStorage("accent") private var accent = 0
    let l: DisplayLanguage
    let ids, first, second, source, serverSource: String
    let shortcut: Bool
    let label, filter: String
    let sharingAvailable: Bool
    @Binding var editor: Editor?
    let chooseFavorites: () -> Void
    @Binding var book: ServerBook
    @State private var previewTheme: WidgetTheme = .discord
    @State private var kind = 0
    @State private var size = 1
    @State private var layout = PeekLayout.compactRoster
    @State private var copied = ""
    @State private var person = 0
    @State private var page = 0

    private var idList: [String] { ActivityList.ids(ids) }
    private var pageCount: Int { (idList.count + ActivityList.limit - 1) / ActivityList.limit }
    private var target: String {
        if kind == 1 { return first }
        if size == 2 { return ActivityList.page(idList, index: page).joined(separator: ",") }
        return idList.indices.contains(person) ? idList[person] : idList.first ?? ""
    }
    private var endpoint: String {
        if kind == 0 { return source }
        return target == first ? serverSource : ""
    }
    private var small: Bool { (kind == 0 || kind == 2) ? size == 0 : kind == 1 && layout.small }
    private var large: Bool { (kind == 0 || kind == 2) ? size == 2 : kind == 1 && layout == .roster }

    @ViewBuilder private func preview(_ now: Date) -> some View {
        if (kind == 0 && library.people.profiles.isEmpty) || (kind == 1 && library.servers.isEmpty) {
            Label(kind == 1 ? l("サーバーを追加", "Add a server") :
                    (book.provider != nil ? l("サーバーで☆を選択", "Star a member in Servers") :
                     l("Lanyardにユーザーを追加", "Add a Lanyard user")), systemImage: "plus.circle")
                .multilineTextAlignment(.center).padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.cell)
        } else if kind == 2 {
            InboxPreview(l: l, book: book, limit: size + 1)
        } else if kind == 3 {
            if let server = library.servers.first {
                VoiceCard(server: server.voicePreview, l: l, fetched: now, limit: 3)
            } else { Text(l("サーバーを追加", "Add Server")) }
        } else if kind == 0 {
            let list = library.people
            if large {
                let visible = ActivityList.page(list.profiles, index: page)
                ActivityListCard(list: ActivityList(profiles: visible), l: l, date: now, fetched: library.updated ?? now)
            } else if let profile = list.profiles.indices.contains(person) ? list.profiles[person] : list.profiles.first {
                ActivityCard(profile: profile, l: l, date: now, fetched: library.updated ?? now, compact: small)
            }
        } else {
            let servers = library.servers
            let item = servers.first ?? Peek(name: "CordPeek", notice: .setup)
            let other = servers.count > 1 ? servers[1] : Peek(name: "Discord", notice: .invalid)
            Card(item: item, second: other, layout: layout, l: l, date: now)
        }
    }

    private func copyButton(_ value: String, _ title: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            copied = value
        } label: {
            Label(copied == value ? l("コピーしました", "Copied") : title,
                  systemImage: copied == value ? "checkmark" : "doc.on.doc")
                .frame(maxWidth: .infinity, minHeight: 46)
        }.cordFont(.headline).foregroundStyle(.white).background(Ink.fills[accent], in: Capsule())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(title: l("ウィジェット", "Widgets"))
                Picker(l("種類", "Type"), selection: $kind) {
                    Text(l("アクティビティ", "Activity")).tag(0)
                    Text(l("サーバー", "Servers")).tag(1)
                    Text(l("通話", "Voice")).tag(3)
                    Text(l("受信箱", "Inbox")).tag(2)
                }.pickerStyle(.segmented)
                if kind == 0 {
                    if book.servers.contains(where: \.bot) {
                        SourcePicker(l: l, book: $book)
                        Text(l("ホームと、取得先を固定していないアクティビティウィジェットに反映されます。",
                               "Changes Home and any Activity widgets without a pinned source."))
                            .cordFont(.caption).foregroundStyle(Ink.quiet)
                    }
                    Picker(l("サイズ", "Size"), selection: $size) {
                        Text(l("小", "Small")).tag(0)
                        Text(l("中", "Medium")).tag(1)
                        Text(l("大", "Large")).tag(2)
                    }.pickerStyle(.segmented)
                    if size == 2 && pageCount > 1 {
                        Picker(l("表示するメンバー", "Members to display"), selection: $page) {
                            ForEach(0..<pageCount, id: \.self) { i in
                                let start = i * ActivityList.limit
                                Text("\(start + 1) – \(min(start + ActivityList.limit, idList.count))").tag(i)
                            }
                        }.pickerStyle(.menu)
                    }
                    if size < 2 && !ids.isEmpty && library.people.profiles.count > 1 {
                        Picker(l("メンバー", "Member"), selection: $person) {
                            ForEach(library.people.profiles.indices, id: \.self) { i in
                                Text(library.people.profiles[i].presence?.discord_user.username ?? "#\(i + 1)").tag(i)
                            }
                        }.pickerStyle(.menu)
                    }
                } else if kind == 2 {
                    Picker(l("サイズ", "Size"), selection: $size) {
                        Text(l("小", "Small")).tag(0)
                        Text(l("中", "Medium")).tag(1)
                        Text(l("大", "Large")).tag(2)
                    }.pickerStyle(.segmented)
                } else if kind == 1 {
                    Picker(l("表示", "Layout"), selection: $layout) {
                        ForEach(PeekLayout.allCases) { item in Text(item.title(l)).tag(item) }
                    }.pickerStyle(.segmented)
                }
                if kind == 1 || kind == 3, !book.servers.isEmpty {
                    Picker(l("既定のサーバー", "Default server"), selection: $book.selected) {
                        ForEach(book.servers) { server in Text(server.name).tag(server.id) }
                    }
                    Text(l("サーバータブと、接続先を固定していないサーバー・通話ウィジェットに反映されます。",
                           "Changes the Servers tab and any Servers or Voice widgets without a pinned server."))
                        .cordFont(.caption).foregroundStyle(Ink.quiet)
                }
                HStack(spacing: 12) {
                    ForEach(WidgetTheme.allCases) { option in
                        Button { previewTheme = option } label: {
                            Circle().fill(option.bodyColor).frame(width: 30, height: 30)
                                .overlay { if option == previewTheme { Image(systemName: "checkmark").foregroundStyle(.white) } }
                        }.accessibilityLabel(Text(LocalizedStringKey(option.rawValue.capitalized)))
                    }
                }
                Text(l("色のプレビューです。実際の色は「ウィジェットを編集」→「背景色」で選びます。",
                       "Preview colors here. Choose Background in Edit Widget to apply one.")).cordFont(.caption).foregroundStyle(Ink.quiet)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    preview(context.date).environment(\.widgetLook, WidgetLook(theme: previewTheme)).frame(width: small ? 158 : nil, height: large ? 338 : 158)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .frame(maxWidth: .infinity)
                }.padding(12).background(Ink.accents[accent].opacity(0.15), in: RoundedRectangle(cornerRadius: 26))
                if kind == 2 {
                    Button { editor = .inbox } label: { Label(l("受信箱を開く", "Open Inbox"), systemImage: "tray") }
                } else if kind == 3 {
                    Text(l("「設定」→「受信箱」で本人確認をすると、あなたとBotに見える鍵付き通話も表示されます。「通話」ウィジェットの編集でサーバーを選び、VCを名前で指定するか「すべてのVC」を選びます。",
                           "Verify in Settings → Inbox to include locked rooms visible to you and the bot. Edit the Voice widget, choose a server, then pick a channel by name or select All Voice Channels."))
                } else {
                    let action: Editor = kind == 0 ? .friends : .servers
                    if target.isEmpty {
                        Button { if kind == 0 { chooseFavorites() } else { editor = action } } label: {
                            Label(action.title(l), systemImage: "plus").frame(maxWidth: .infinity, minHeight: 46)
                        }.cordFont(.headline).foregroundStyle(.white).background(Ink.fills[accent], in: Capsule())
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        if sharingAvailable {
                            Label(l("アプリと自動連携", "Linked to the app"), systemImage: "checkmark.circle.fill")
                                .cordFont(.headline).foregroundStyle(Ink.accents[1])
                            if kind == 0 {
                                Text(l("アクティビティを追加すると、お気に入りが自動で反映されます。IDの入力は不要です。",
                                       "Add the Activity widget to follow your favorites automatically. No IDs required."))
                                if !large {
                                    Text(l("「ウィジェットを編集」でランダム表示をオフにし、「表示する人」からお気に入りの名前を選びます。",
                                           "In Edit Widget, turn off Shuffle Favorites and choose a name under Favorite member."))
                                    FavoriteOrderButton(l: l, book: $book)
                                    Text(l("「お気に入りをランダム表示」はゲーム、音楽、その他の活動の順で約5分ごとに切り替えます。活動中の人がいないときはオンラインの人を優先します。",
                                           "Shuffle Favorites rotates about every five minutes, starting with games, then music, then other activities. When no one is active, online favorites come first."))
                                } else {
                                    Text(l("「ウィジェットを編集」で「個別に選ぶ」をオンにすると、お気に入りから最大4人を名前で選べます。オンラインの人から順に表示します。",
                                           "Turn on Choose individually in Edit Widget to pick up to four favorites by name. Online members appear first."))
                                    if idList.count > ActivityList.limit {
                                        Text(l("この組を表示するには「個別に選ぶ」をオフにし、「表示位置」を\(page + 1)にします。",
                                               "To show this group, turn off Choose individually and set Position to \(page + 1)."))
                                    }
                                }
                            } else {
                                Text(l("サーバーを追加すると、アプリの設定を使います。オンラインを優先し、同じ区分では★を先に表示します。",
                                       "Add Servers to use the app’s settings. Online members come first, with favorites first within each group."))
                                if layout == .pair { Text(l("小サイズの編集で「2件表示」をオンにします。", "Enable Two Servers on a small widget.")) }
                            }
                        } else {
                            Label(l("共有設定を確認", "Check sharing"), systemImage: "exclamationmark.triangle").cordFont(.headline)
                            Text(l("共有領域を開けません。署名時にApp Groupsと拡張機能を保持するか、手動設定を使ってください。",
                                   "Shared storage is unavailable. Keep App Groups and the widget extension when signing, or use manual settings."))
                        }
                        if !target.isEmpty {
                            DisclosureGroup(l("手動で固定する", "Pin manually")) {
                                Text(l("ウィジェットの編集で「アプリと自動連携」をオフにし、コピーした値をID欄に貼り付けます。",
                                       "Turn off Sync with App in Edit Widget, then paste the copied value into the ID field."))
                                copyButton(WidgetInput.copy(target, source: endpoint), l("設定をコピー", "Copy Settings"))
                                if kind == 1 && layout == .pair && !second.isEmpty {
                                    copyButton(WidgetInput.copy(second, source: book.other?.guildAPI ?? ""), l("2件目をコピー", "Copy Second Server"))
                                }
                            }
                        }
                    }.cordFont(.subheadline).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ink.cell, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
            .onChange(of: ids) { _,_ in person = 0; page = 0 }
            .onChange(of: target) { _,_ in copied = "" }
    }
}

private struct FavoriteOrderButton: View {
    let l: DisplayLanguage
    @Binding var book: ServerBook
    @EnvironmentObject private var library: Library
    @State private var editing = false
    @State private var order: [String] = []

    private var title: String { l("お気に入りを並べ替える", "Reorder favorites") }

    var body: some View {
        if book.favorites.count > 1 {
            Button {
                order = book.favorites
                editing = true
            } label: {
                Label(title, systemImage: "list.number").frame(minHeight: 44)
            }.sheet(isPresented: $editing) { editor }
        }
    }

    private var editor: some View {
        let names = book.provider?.names ?? (book.activity.isEmpty ? book.lanyardNames :
            FavoriteName.collect(favorites: order, members: [], people: library.people))
        return NavigationStack {
            List {
                Section {
                    ForEach(Array(order.enumerated()), id: \.element) { index, id in
                        HStack {
                            Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                                .frame(minWidth: 26, alignment: .trailing)
                            VStack(alignment: .leading) {
                                Text(names[id]?.display ?? "…\(id.suffix(4))").lineLimit(1)
                                if let username = names[id]?.username {
                                    Text("@\(username)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }.onMove { order.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text(book.providerTitle)
                } footer: {
                    Text(l("同じサイズのアクティビティを人数分追加し、ランダム表示をオフにします。「表示する人」は空欄にして「名前未指定時の順番」に1、2、3…と入力します。ホーム画面で重ねると上下にスワイプできます。",
                           "Add one Activity widget per person, all the same size. Turn off shuffle, leave Favorite member empty and set Position if no name to 1, 2, 3 and so on. Stack them on the Home Screen and swipe up or down."))
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l("キャンセル", "Cancel")) { editing = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(l("完了", "Done")) {
                        book.setFavorites(order, server: book.activity)
                        editing = false
                    }
                }
            }
        }
    }
}

struct Preferences: View {
    @AppStorage("excludedApps") private var excluded = ""
    @AppStorage("songService") private var service = MusicService.automatic
    @Binding var language: DisplayLanguage
    @Binding var theme: AppTheme
    @Binding var accent: Int
    @Binding var book: ServerBook
    @Binding var editor: Editor?
    let chooseFavorites: () -> Void
    private var l: DisplayLanguage { language }

    var body: some View {
        List {
            PageTitle(title: l("設定", "Settings")).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            Section(l("表示", "Appearance")) {
                Picker(selection: $language) {
                    ForEach(DisplayLanguage.allCases) { option in Text(option.title).tag(option) }
                } label: { Label(l("言語", "Language"), systemImage: "globe") }
                Picker(selection: $accent) {
                    Text(l("ブルーパープル", "Blurple")).tag(0)
                    Text(l("ミント", "Mint")).tag(1)
                    Text(l("ローズ", "Rose")).tag(2)
                } label: { Label(l("アクセントカラー", "Accent"), systemImage: "paintpalette.fill") }
                Picker(selection: $theme) {
                    Label(l("システムに合わせる", "System"), systemImage: "circle.lefthalf.filled").tag(AppTheme.system)
                    Label(l("ライト", "Light"), systemImage: "sun.max.fill").tag(AppTheme.light)
                    Label(l("ダーク", "Dark"), systemImage: "moon.fill").tag(AppTheme.dark)
                } label: { Label(l("テーマ", "Theme"), systemImage: "circle.lefthalf.filled") }
                    .pickerStyle(.menu)
            }.listRowBackground(Ink.cell)
            Section(l("アクティビティ", "Activity")) {
                Picker(l("曲を開くアプリ", "Open songs in"), selection: $service) {
                    Text(l("自動", "Automatic")).tag(MusicService.automatic)
                    Text("Spotify").tag(MusicService.spotify)
                    Text("Apple Music").tag(MusicService.apple)
                    Text("YouTube Music").tag(MusicService.youtube)
                }
                NavigationLink {
                    ExclusionEditor(l: l, saved: $excluded, draft: excluded)
                } label: {
                    Label(l("非表示にするアプリ", "Hidden apps"), systemImage: "eye.slash")
                    Spacer()
                    Text("\(ActivityFilter(excluded).blocked.count)").foregroundStyle(Ink.quiet)
                }
            }.listRowBackground(Ink.cell)
            Section(l("サーバーと受信箱", "Servers and Inbox")) {
                Button { editor = .add } label: { Label(Editor.add.title(l), systemImage: "link") }
                Button { editor = .servers } label: {
                    HStack {
                        Label(Editor.servers.title(l), systemImage: "server.rack")
                        Spacer()
                        Text("\(book.servers.count)").foregroundStyle(Ink.quiet)
                    }
                }
                Button { editor = .inbox } label: { Label(l("受信箱", "Inbox"), systemImage: "tray.fill") }
                if book.provider != nil {
                    Button(action: chooseFavorites) { Label(l("メンバーからお気に入りを選択", "Star server members"), systemImage: "star") }
                }
            }.listRowBackground(Ink.cell)
            Section {
                SourcePicker(l: l, book: $book)
                Button { editor = .lanyard } label: {
                    Label(l("LanyardのユーザーIDを管理", "Manage Lanyard user IDs"), systemImage: "person.2")
                }
                if book.activity == "legacy" { Button(l("以前のAPIを管理", "Manage previous API")) { editor = .friends } }
            } header: { Text(l("ホームのアクティビティ", "Home activity")) }
              footer: { Text(l("Lanyardには公開ユーザーのIDだけを登録します。Botを使う場合はサーバーのメンバーを★で選びます。",
                               "Use Lanyard for public user IDs. For a bot, star members on the Servers tab.")) }
                .listRowBackground(Ink.cell)
            Section {
                HStack {
                    Image("PeekMark").resizable().frame(width: 40, height: 40)
                    Text("CordPeek").cordFont(.body, weight: .bold)
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").foregroundStyle(Ink.quiet)
                }
            }.listRowBackground(Ink.cell)
        }.scrollContentBackground(.hidden).background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
    }
}

private struct ExclusionEditor: View {
    let l: DisplayLanguage
    @Binding var saved: String
    @State var draft: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section {
                TextField("Spotify, Visual Studio Code", text: $draft, axis: .vertical)
                    .lineLimit(4...10).autocorrectionDisabled().textInputAutocapitalization(.never)
            } footer: {
                Text(l("Discordに表示されるアプリ名を改行またはカンマで区切ります。アプリとウィジェットの両方に反映されます。",
                       "Separate Discord app names with commas or new lines. Applies to the app and widgets."))
            }
        }.navigationTitle(l("非表示にするアプリ", "Hidden apps"))
            .toolbar { Button(l("保存", "Save")) { saved = draft; dismiss() } }
    }
}

private extension Peek {
    var voicePreview: Peek {
        var copy = self
        copy.rows = voiceParticipants()
        copy.faces = [:]
        for (i, member) in copy.rows.prefix(3).enumerated() {
            if let index = rows.firstIndex(where: { $0.id == member.id }) { copy.faces[i] = faces[index] }
        }
        return copy
    }
}
