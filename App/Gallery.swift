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
    @State private var kind = 0
    @State private var size = 1
    @State private var layout = PeekLayout.compactRoster
    @State private var copied = ""
    @State private var person = 0
    @State private var page = 0
    @State private var serverIndex = 0

    private var idList: [String] { ActivityList.ids(ids) }
    private var pageCount: Int { (idList.count + ActivityList.limit - 1) / ActivityList.limit }
    private var target: String {
        if kind == 1 { return serverIndex == 1 && !second.isEmpty && layout != .pair ? second : first }
        if size == 2 { return ActivityList.page(idList, index: page).joined(separator: ",") }
        return idList.indices.contains(person) ? idList[person] : idList.first ?? ""
    }
    private var endpoint: String {
        if kind == 0 { return source }
        return target == first ? serverSource : ""
    }
    private var small: Bool { kind == 0 ? size == 0 : kind == 1 && layout.small }
    private var large: Bool { kind == 0 ? size == 2 : kind == 2 || layout == .roster }

    @ViewBuilder private func preview(_ now: Date) -> some View {
        if (kind == 0 && library.people.profiles.isEmpty) || (kind == 1 && library.servers.isEmpty) {
            Label(kind == 0 && BotConfig.linked(serverSource: serverSource, source: source)
                  ? l("サーバーで☆を選択", "Star a member in Servers")
                  : l("IDを追加してください", "Add an ID"), systemImage: "plus.circle")
                .multilineTextAlignment(.center).padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.cell)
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
            let index = layout == .pair || !servers.indices.contains(serverIndex) ? 0 : serverIndex
            let item = servers.indices.contains(index) ? servers[index] : Peek.sample
            let other = servers.count > 1 ? servers[1] : Peek(name: "Discord", notice: .invalid)
            Card(item: item, second: other, layout: kind == 2 ? .inbox : layout, l: l, date: now)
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
                    Text(l("受信箱", "Inbox")).tag(2)
                }.pickerStyle(.segmented)
                if kind == 0 {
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
                } else if kind == 1 {
                    Picker(l("表示", "Layout"), selection: $layout) {
                        ForEach(PeekLayout.allCases.filter { $0 != .inbox }) { item in Text(item.title(l)).tag(item) }
                    }.pickerStyle(.segmented)
                    if layout != .pair && library.servers.count > 1 {
                        Picker(l("サーバー", "Server"), selection: $serverIndex) {
                            ForEach(library.servers.indices, id: \.self) { i in Text(library.servers[i].name).tag(i) }
                        }
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    preview(context.date).frame(width: small ? 158 : nil, height: large ? 338 : 158)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .frame(maxWidth: .infinity)
                }.padding(12).background(Ink.accents[accent].opacity(0.15), in: RoundedRectangle(cornerRadius: 26))
                if kind == 2 {
                    Text(l("受信箱は見本です。実際の投稿は取得しません。", "Inbox is a preview with sample messages."))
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
                                    Text(l("「ウィジェットを編集」で「お気に入りをランダム表示」をオンにすると、約5分ごとに表示する人が替わります。切り替え時刻はiOSが調整します。",
                                           "Enable Shuffle Favorites in Edit Widget to rotate people at roughly five-minute intervals. iOS controls the timing."))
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
                                else if serverIndex == 1 { Text(l("ウィジェットの編集で「2件目を表示」をオンにします。", "Enable Show Second Server in Edit Widget.")) }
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
                                    copyButton(second, l("2件目をコピー", "Copy Second Server"))
                                }
                            }
                        }
                    }.cordFont(.subheadline).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ink.cell, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
            .onChange(of: ids) { _,_ in person = 0; page = 0 }
            .onChange(of: second) { _,_ in serverIndex = 0 }
            .onChange(of: target) { _,_ in copied = "" }
    }
}

struct Preferences: View {
    @AppStorage("excludedApps") private var excluded = ""
    @AppStorage("songService") private var service = MusicService.automatic
    @Binding var language: DisplayLanguage
    @Binding var theme: AppTheme
    @Binding var accent: Int
    let source: String
    @Binding var editor: Editor?
    let connect: () -> Void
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
            Section(l("管理", "Manage")) {
                Button(action: connect) { Label(l("Botに接続", "Connect Bot"), systemImage: "network") }
                Button(action: chooseFavorites) { Label(Editor.friends.title(l), systemImage: "person.2.fill") }
                Button { editor = .servers } label: { Label(Editor.servers.title(l), systemImage: "server.rack") }
            }.listRowBackground(Ink.cell)
            Section(header: Text(l("アクティビティ連携", "Activity Connection")),
                    footer: Text(l("Lanyard または自分のBot用APIを使えます。設定した取得先にユーザーIDが送られます。", "Choose Lanyard or your bot API. User IDs are sent to your selected service."))) {
                Button { editor = .source } label: {
                    HStack {
                        Label(l("取得先", "Source"), systemImage: "link")
                        Spacer()
                        Text(source.isEmpty ? "Lanyard" : (URL(string: source)?.host ?? "API")).foregroundStyle(Ink.quiet)
                        Image(systemName: "chevron.right").font(.caption)
                    }
                }
            }.listRowBackground(Ink.cell)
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
