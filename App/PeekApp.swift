import SwiftUI
import UIKit
import WidgetKit

@main
struct PeekApp: App {
    var body: some Scene {
        WindowGroup {
            RootView().onOpenURL { url in
                guard let target = Destination(url.absoluteString) else { return }
                UIApplication.shared.open(target.url)
            }
        }
    }
}

enum AppTheme: String {
    case system, light, dark

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum Ink {
    static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
    static let canvas = pair(0xf1f2f7, 0x18191e)
    static let cell = pair(0xffffff, 0x25262e)
    static let quiet = pair(0x535665, 0xb5b8c7)
    static let accents = [pair(0x4745bd, 0xadb5ff), pair(0x00694f, 0x69e2b5), pair(0xa31c5b, 0xffa5cb)]
    static let fills = [pair(0x5554dc, 0x5554dc), pair(0x00694f, 0x00694f), pair(0xa31c5b, 0xa31c5b)]
}

@MainActor
final class Library: ObservableObject {
    @Published var people = ActivityList(profiles: [])
    @Published var servers: [Peek] = []
    @Published var current = 0
    @Published var loadingPeople = false
    @Published var loadingServers = false
    @Published var updated: Date?
    private var peopleRequest = 0
    private var serversRequest = 0
    private var lastSecondRefresh = Date.distantPast
    var server: Peek { servers.indices.contains(current) ? servers[current] : Peek(name: "Discord", notice: .setup) }

    private var widgetUpdates: [LiveWidgetKind: Date] = [:]

    func notifyWidgets(_ kind: LiveWidgetKind, musicChanged: Bool = false) {
        // An unrelated presence event, or a brief stop between songs, must
        // not suppress the next track for the full 30-second cooldown.
        guard musicChanged || Date().timeIntervalSince(widgetUpdates[kind] ?? .distantPast) >= 30 else { return }
        widgetUpdates[kind] = Date()
        WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue)
    }

    func refreshPeople(_ ids: String, _ source: String) async {
        peopleRequest += 1
        let request = peopleRequest
        loadingPeople = people.profiles.isEmpty
        defer { if request == peopleRequest { loadingPeople = false } }
        #if targetEnvironment(simulator)
        if UserDefaults.standard.object(forKey: "previewTab") != nil { people = .sample; return }
        #endif
        let value = await ActivityList.loadFavorites(ActivityList.ids(ids)) { await Profile.fetch($0, source: source) }
        guard !Task.isCancelled, request == peopleRequest else { return }
        let fetched = Date()
        if !value.profiles.isEmpty, value.tracks(at: fetched) != people.tracks(at: updated ?? fetched) {
            notifyWidgets(.activity, musicChanged: true)
        }
        people = value
        updated = value.profiles.isEmpty ? nil : fetched
    }

    func refreshServers(_ first: String, _ second: String, _ title: String, _ filter: String, _ shortcut: Bool, _ serverSource: String, favorites: Set<String>, automatic: Bool = false) async {
        serversRequest += 1
        let request = serversRequest
        loadingServers = servers.isEmpty
        defer { if request == serversRequest { loadingServers = false } }
        #if targetEnvironment(simulator)
        if UserDefaults.standard.object(forKey: "previewTab") != nil { servers = [.rosterDemo, .second]; return }
        #endif
        async let a = Peek.load(first, label: title, shortcut: shortcut, roster: true, filter: filter, source: serverSource, favorites: favorites)
        let results: [Peek]
        if automatic, servers.count == 2, Date().timeIntervalSince(lastSecondRefresh) < 60 {
            results = [await a, servers[1]]
        } else {
            async let b = Peek.load(second, label: "", shortcut: shortcut, roster: true, filter: filter)
            results = await [a, b]
            if request == serversRequest { lastSecondRefresh = Date() }
        }
        guard !Task.isCancelled, request == serversRequest else { return }
        if let previous = servers.first, let next = results.first, next.notice == nil,
           previous.rowActivities.filter({ $0.value.kind == .music }) != next.rowActivities.filter({ $0.value.kind == .music }) {
            notifyWidgets(.servers, musicChanged: true)
        }
        servers = results.filter { $0.notice != .setup }
        if !servers.indices.contains(current) { current = 0 }
    }
}

enum Editor: String, Identifiable {
    case friends, servers, source
    var id: String { rawValue }
    func title(_ l: DisplayLanguage) -> String {
        switch self {
        case .friends: return l("お気に入りを編集", "Edit Favorites")
        case .servers: return l("サーバーを編集", "Edit Servers")
        case .source: return l("アクティビティの取得先", "Activity Source")
        }
    }
}

struct RootView: View {
    @StateObject private var library = Library()
    @AppStorage("language") private var language = DisplayLanguage.system
    @AppStorage("appTheme") private var theme = AppTheme.system
    @AppStorage("excludedApps") private var excluded = ""
    @AppStorage("accent") private var accent = 0
    @AppStorage("groupIDs") private var ids = ""
    @AppStorage("user") private var user = ""
    @AppStorage("target") private var first = ""
    @AppStorage("second") private var second = ""
    @AppStorage("label") private var label = ""
    @AppStorage("filter") private var filter = ""
    @AppStorage("shortcut") private var shortcut = false
    @AppStorage("source") private var source = ""
    @AppStorage("serverSource") private var serverSource = ""
    @Environment(\.scenePhase) private var phase
    @State private var connecting = false
    @State private var editor: Editor?
    @State private var peopleRevision = 0
    @State private var serverRevision = 0
    private var favorites: String { ids.isEmpty ? user : ids }
    @State private var sharingAvailable = false
    private var widgetSettings: WidgetSettings {
        let ids = ActivityList.ids(favorites)
        let server = library.servers.first
        let members = usesBot && server?.supportsFavorites == true ? server?.members ?? [] : []
        let names = FavoriteName.collect(favorites: ids, members: members, people: library.people)
        return WidgetSettings(favorites: ids, source: source,
                              first: first, second: second, serverSource: serverSource, label: label,
                              filter: filter, shortcut: shortcut, language: language.rawValue,
                              names: names.isEmpty ? nil : names, excluded: excluded)
    }

    private func publishSettings(_ value: WidgetSettings) {
        sharingAvailable = WidgetStore.save(value)
        if sharingAvailable { WidgetCenter.shared.reloadAllTimelines() }
    }

    private var usesBot: Bool {
        !first.isEmpty && !shortcut && BotConfig.linked(serverSource: serverSource, source: source)
    }
    private var favoriteIDs: Binding<[String]> {
        Binding(get: { ActivityList.ids(favorites) }, set: { values in
            ids = values.joined(separator: ",")
            user = values.first ?? ""
            library.people = ActivityList(profiles: [])
            library.updated = nil
            peopleRevision += 1
            serverRevision += 1
        })
    }

    private func chooseFavorites() {
        if usesBot {
            library.current = 0
            selected = .servers
        } else { editor = .friends }
    }
    private var l: DisplayLanguage { language }

    @State private var selected = CordTab.home

    @ViewBuilder private func screen(_ tab: CordTab) -> some View {
        NavigationStack {
            switch tab {
            case .home:
                HomeScreen(l: l, edit: chooseFavorites, connect: { connecting = true },
                           usesBot: usesBot, favorites: favoriteIDs)
                    .refreshable { await library.refreshPeople(favorites, source) }
            case .servers:
                ServerScreen(l: l, edit: { editor = .servers }, connect: { connecting = true },
                             usesBot: usesBot, favorites: favoriteIDs, showHome: { selected = .home })
                    .refreshable { await library.refreshServers(first, second, label, filter, shortcut, serverSource, favorites: Set(widgetSettings.favorites)) }
            case .widgets:
                Gallery(l: l, ids: favorites, first: first, second: second, source: source, serverSource: serverSource,
                        shortcut: shortcut, label: label, filter: filter, sharingAvailable: sharingAvailable, editor: $editor, chooseFavorites: chooseFavorites)
            case .settings:
                Preferences(language: $language, theme: $theme, accent: $accent, source: source, editor: $editor, connect: { connecting = true }, chooseFavorites: chooseFavorites)
            }
        }
    }

    var body: some View {
        CordNavigation(selection: $selected, language: l) { tab in
            screen(tab)
        }
        .preferredColorScheme(theme.scheme)
        .environmentObject(library)
        .cordFont(.body)
        .tint(Ink.accents[accent])
        .task(id: peopleRevision) {
            guard phase == .active, selected == .home || selected == .widgets else { return }
            var changed = false
            while !Task.isCancelled {
                await library.refreshPeople(favorites, source)
                if favorites.isEmpty || Task.isCancelled { return }
                do {
                    if changed { library.notifyWidgets(.activity) }
                    changed = try await LiveRefresh.wait(source, after: library.people.revision,
                                                         fallback: source.isEmpty ? 30 : 5,
                                                         musicEnds: library.people.musicEnds)
                } catch { return }
            }
        }
        .task(id: serverRevision) {
            guard phase == .active, selected == .servers || selected == .widgets else { return }
            var automatic = false
            var changed = false
            while !Task.isCancelled {
                await library.refreshServers(first, second, label, filter, shortcut, serverSource, favorites: Set(widgetSettings.favorites), automatic: automatic)
                if first.isEmpty || shortcut || Task.isCancelled { return }
                automatic = true
                do {
                    if changed { library.notifyWidgets(.servers) }
                    changed = try await LiveRefresh.wait(serverSource, after: library.servers.first?.revision,
                                                         fallback: serverSource.isEmpty ? 60 : 8,
                                                         musicEnds: library.servers.first?.musicEnds ?? [])
                } catch { return }
            }
        }
        .onChange(of: widgetSettings, initial: true) { _, settings in publishSettings(settings) }
        .onChange(of: excluded) { _, _ in peopleRevision += 1; serverRevision += 1 }
        .onChange(of: selected) { _, _ in peopleRevision += 1; serverRevision += 1 }
        .onChange(of: phase) { _, next in
            peopleRevision += 1
            serverRevision += 1
            if next == .active && !sharingAvailable { publishSettings(widgetSettings) }
            if next == .background {
                if !favorites.isEmpty { library.notifyWidgets(.activity) }
                if !first.isEmpty && !shortcut { library.notifyWidgets(.servers) }
            }
        }
        .sheet(isPresented: $connecting) {
            BotSetup(l: l, existing: serverSource, source: source, first: first) { base, config in
                let keep = config.reconnecting(base, serverSource: serverSource, source: source, first: first)
                if !keep {
                    favoriteIDs.wrappedValue = config.user_ids
                    first = config.guild_id
                    label = ""
                    filter = ""
                    library.servers = []
                }
                source = base.appendingPathComponent("users").absoluteString
                serverSource = base.appendingPathComponent("guilds").absoluteString
                shortcut = false
                library.current = 0
                peopleRevision += 1
                serverRevision += 1
                selected = favorites.isEmpty ? .servers : .home
            }
        }
        .sheet(item: $editor) { kind in
            EditScreen(kind: kind, l: l, ids: favorites, first: first, second: second, title: label,
                       filter: filter, shortcut: shortcut, source: source, serverSource: serverSource) { draft in
                switch kind {
                case .friends:
                    favoriteIDs.wrappedValue = ActivityList.ids(draft.ids)
                case .servers:
                    first = draft.first.trimmingCharacters(in: .whitespacesAndNewlines)
                    second = draft.second.trimmingCharacters(in: .whitespacesAndNewlines)
                    label = draft.title
                    filter = draft.filter
                    shortcut = draft.shortcut
                    serverSource = draft.serverSource
                    library.current = 0
                    serverRevision += 1
                case .source:
                    library.people = ActivityList(profiles: [])
                    source = draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
                    peopleRevision += 1
                }
            }
        }
    }
}

struct EditScreen: View {
    let kind: Editor
    let l: DisplayLanguage
    @State var ids: String
    @State var first: String
    @State var second: String
    @State var title: String
    @State var filter: String
    @State var shortcut: Bool
    @State var source: String
    @State var serverSource: String
    let save: (EditScreen) -> Void
    @Environment(\.dismiss) private var dismiss

    var issue: String? {
        switch kind {
        case .friends:
            let entries = ActivityList.ids(ids)
            if entries.count > ActivityList.limit { return l("4人まで指定できます。", "Choose up to four people.") }
            if entries.contains(where: { !Profile.validID($0) }) { return l("数字のユーザーIDを確認してください。", "Check the numeric user IDs.") }
        case .servers:
            if !second.isEmpty && first.isEmpty { return l("1件目から入力してください。", "Enter the first server first.") }
            if [first,second].contains(where: { !$0.isEmpty && Destination($0) == nil }) {
                return l("サーバーIDかチャンネルリンクを入力してください。", "Enter a server ID or channel link.")
            }
        case .source:
            if Profile.endpoint(source) == nil { return l("認証情報を含まないHTTPS URLを指定してください。", "Use an HTTPS URL without credentials.") }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                switch kind {
                case .friends:
                    Section("Discord ID") {
                        TextField(l("ユーザーIDを入力", "User IDs"), text: $ids, axis: .vertical)
                            .keyboardType(.numbersAndPunctuation).lineLimit(2...6)
                        Text(l("カンマか改行で4人まで。空欄で登録を解除します。", "Up to four IDs separated by commas or new lines. Clear to remove all."))
                        Text(l("保存するとIDを次の取得先に送信します。", "Saving sends IDs to the following service."))
                        Text(source.isEmpty ? "Lanyard" : source).cordFont(.footnote)
                    }
                case .servers:
                    Section(l("サーバーID または リンク", "Server ID or link")) {
                        TextField(l("1件目", "First"), text: $first)
                        TextField(l("2件目（任意）", "Second (optional)"), text: $second)
                        TextField(l("1件目の表示名", "First server name"), text: $title)
                        TextField(l("ウィジェットのメンバー絞り込み", "Widget member filter"), text: $filter)
                        Toggle(l("ショートカットのみ", "Shortcut only"), isOn: $shortcut)
                    }
                    if !serverSource.isEmpty {
                        Text(l("1件目はBotから取得します。2件目にはDiscordの公開APIを使います。", "The first server uses the bot. The second uses Discord’s public API."))
                        Button(l("1件目も公開APIに切り替える", "Use the public API for both"), role: .destructive) { serverSource = "" }
                    } else {
                        Text(l("人数表示にはDiscordの公開ウィジェットかBotが必要です。", "Counts require the public widget or a bot."))
                    }
                case .source:
                    Section(l("自分のBot用API", "Your Bot API")) {
                        TextField("https://example.org/v1/users", text: $source).keyboardType(.URL)
                        Text(l("空欄ならLanyardを使います。自分のAPIは末尾に /ユーザーID を付けてLanyardと同じ形式で取得します。Botトークンは入力しないでください。",
                               "Leave blank for Lanyard. Your API must return Lanyard-compatible data at /{userID}. Never enter a bot token."))
                        Text(l("保存すると登録済みのIDをこの取得先に送信します。自動連携中のウィジェットにも反映します。",
                               "Saving sends your saved IDs here. Linked widgets will also use this URL."))
                    }
                }
                if let issue { Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .navigationTitle(kind.title(l)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(l("キャンセル", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(l("保存", "Save")) { save(self); dismiss() }.disabled(issue != nil)
                }
            }
        }.cordFont(.body).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}
