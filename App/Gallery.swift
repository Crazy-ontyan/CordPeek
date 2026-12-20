import SwiftUI
import UIKit

struct Gallery: View {
    @EnvironmentObject private var library: Library
    @AppStorage("accent") private var accent = 0
    let l: DisplayLanguage
    let ids, first, second, source, serverSource: String
    let shortcut: Bool
    let label, filter: String
    @Binding var editor: Editor?
    let chooseFavorites: () -> Void
    @State private var kind = 0
    @State private var size = 1
    @State private var layout = PeekLayout.voice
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
            Card(item: forCard(item), second: other, layout: kind == 2 ? .inbox : layout, l: l)
        }
    }

    private func forCard(_ value: Peek) -> Peek {
        var result = value
        if layout == .voice { result.faces = value.voiceFaces }
        return result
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
                    } else {
                        copyButton(WidgetInput.copy(target, source: endpoint),
                                   endpoint.isEmpty ? l("ID・リンクをコピー", "Copy ID or Link") : l("取得先とIDをまとめてコピー", "Copy Source and IDs"))
                        if kind == 1 && layout == .pair && !second.isEmpty {
                            copyButton(second, l("2件目をコピー", "Copy Second Server"))
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l("ホーム画面に追加", "Add to Home Screen"), systemImage: "plus.square.dashed").cordFont(.headline)
                        Text(l("ホーム画面でCordPeekを追加し、長押しして「ウィジェットを編集」からIDを貼り付けます。",
                               "Add CordPeek on the Home Screen. Long press, choose Edit Widget and paste the ID."))
                        if !endpoint.isEmpty {
                            Text(l("コピーした設定をそのままID欄に貼り付けます。取得先も含まれています。IDだけでは公開APIを使います。",
                                   "Paste the entire value in the ID field. It includes your endpoint. IDs alone use the default public service."))
                        }
                        if kind == 1 {
                            Text(small ? l("小サイズ", "Small") : large ? l("大サイズ", "Large") : l("中サイズ", "Medium"))
                            if layout == .pair { Text(l("「2件表示」をオンにして両方のIDを入力します。", "Enable Two Servers and enter both IDs.")) }
                            if shortcut { Text(l("「ショートカットのみ」をオンにします。","Enable Shortcut Only.")) }
                            if !label.isEmpty || !filter.isEmpty { Text(l("表示名や絞り込みも個別に設定します。", "Set the name and filter separately.")) }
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
    @Binding var language: DisplayLanguage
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
                LabeledContent { Text(l("iPhoneに合わせる", "System")) } label: {
                    Label(l("外観", "Appearance"), systemImage: "circle.lefthalf.filled")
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
