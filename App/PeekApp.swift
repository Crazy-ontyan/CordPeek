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

    func reset() {
        peopleRequest += 1
        serversRequest += 1
        current = 0
        people = ActivityList(profiles: [])
        updated = nil
        servers = []
        loadingServers = false
        loadingPeople = false
    }

    func refreshServers(_ book: ServerBook, pair: Bool = false) async {
        serversRequest += 1
        let request = serversRequest
        loadingServers = servers.isEmpty
        defer { if request == serversRequest { loadingServers = false } }
        #if targetEnvironment(simulator)
        if UserDefaults.standard.object(forKey: "previewTab") != nil { servers = [.rosterDemo, .second]; return }
        #endif
        guard let record = book.current else { servers = []; return }
        let server = await record.load()
        guard !Task.isCancelled, request == serversRequest else { return }
        var results = [server]
        if pair, let other = book.other {
            if servers.count == 2 && Date().timeIntervalSince(lastSecondRefresh) < 60 {
                results.append(servers[1])
            } else {
                results.append(await other.load())
                lastSecondRefresh = Date()
            }
        }
        guard !Task.isCancelled, request == serversRequest else { return }
        if let previous = servers.first, server.notice == nil {
            if previous.rowActivities != server.rowActivities { notifyWidgets(.servers, musicChanged: true) }
            if previous.voiceParticipants().map(\.id) != server.voiceParticipants().map(\.id) { notifyWidgets(.voice) }
        }
        servers = results
        if !servers.indices.contains(current) { current = 0 }
    }
}

extension ServerRecord {
    func load() async -> Peek {
        await Peek.load(target, label: title, shortcut: shortcut, roster: true, filter: filter,
                        source: guildAPI, favorites: Set(favorites))
    }
}

enum Editor: String, Identifiable {
    case friends, servers, add, inbox, lanyard
    var id: String { rawValue }
    func title(_ l: DisplayLanguage) -> String {
        switch self {
        case .lanyard: return "Lanyard"
        case .friends: return l("お気に入りを編集", "Edit Favorites")
        case .servers: return l("サーバーを管理", "Manage Servers")
        case .add: return l("サーバーを追加", "Add Server")
        case .inbox: return l("受信箱", "Inbox")
        }
    }
}

struct RootView: View {
    @StateObject private var library = Library()
    @AppStorage("language") private var language = DisplayLanguage.system
    @AppStorage("appTheme") private var theme = AppTheme.system
    @AppStorage("accent") private var accent = 0
    @AppStorage("excludedApps") private var excluded = ""
    @Environment(\.scenePhase) private var phase
    @State private var book = ServerBook.load()
    @State private var selected = CordTab.home
    @State private var editor: Editor?
    @State private var revision = 0
    @State private var sharingAvailable = false
    private var l: DisplayLanguage { language }
    private var favorites: String { book.favorites.joined(separator: ",") }

    private var snapshot: WidgetSettings {
        let active = book.current
        let names = book.provider?.names ?? (book.activity.isEmpty ? book.lanyardNames : [:])
        return WidgetSettings(favorites: book.favorites, source: book.source, first: active?.target ?? "",
            second: book.other?.target ?? "", serverSource: active?.guildAPI ?? "",
            label: active?.title ?? "", filter: active?.filter ?? "", shortcut: active?.shortcut ?? false,
            language: language.rawValue, names: names, excluded: excluded, book: book)
    }

    private func chooseFavorites() {
        if let record = book.provider {
            book.selected = record.id
            selected = .servers
        } else { editor = .friends }
    }

    private func selection(_ id: String) -> Binding<[String]> {
        Binding(get: { book.servers.first { $0.id == id }?.favorites ?? book.favorites },
                set: { values in book.setFavorites(values, server: id) })
    }

    private func cacheNames() {
        let people = library.people
        if let i = book.servers.firstIndex(where: { $0.id == book.activity }) {
            let names = FavoriteName.collect(favorites: book.favorites, members: [], people: people)
            book.servers[i].names.merge(names) { _, new in new }
        } else if book.activity.isEmpty {
            book.lanyardNames.merge(FavoriteName.collect(favorites: book.lanyard, members: [], people: people)) { _, new in new }
        }
    }

    @ViewBuilder private func screen(_ tab: CordTab) -> some View {
        NavigationStack {
            switch tab {
            case .home:
                HomeScreen(l: l, edit: chooseFavorites, connect: { editor = .add },
                           usesBot: book.provider != nil, favorites: selection(book.activity), book: $book)
                    .refreshable { await library.refreshPeople(favorites, book.source) }
            case .servers:
                ServerScreen(l: l, edit: { editor = .servers }, connect: { editor = .add },
                             usesBot: book.current?.bot == true, favorites: selection(book.selected),
                             showHome: { book.activity = book.selected; selected = .home }, book: $book, inbox: { editor = .inbox })
                    .refreshable { await library.refreshServers(book) }
            case .widgets:
                Gallery(l: l, ids: favorites, first: snapshot.first, second: snapshot.second,
                        source: book.source, serverSource: snapshot.serverSource, shortcut: snapshot.shortcut,
                        label: snapshot.label, filter: snapshot.filter, sharingAvailable: sharingAvailable,
                        editor: $editor, chooseFavorites: chooseFavorites, book: $book)
            case .settings:
                Preferences(language: $language, theme: $theme, accent: $accent, book: $book, editor: $editor,
                            chooseFavorites: chooseFavorites)
            }
        }
    }

    private var requestKey: ServerBook {
        var key = book
        key.lanyardNames = [:]
        for i in key.servers.indices { key.servers[i].names = [:] }
        return key
    }

    var body: some View {
        CordNavigation(selection: $selected, language: l) { tab in screen(tab) }
        .preferredColorScheme(theme.scheme).environmentObject(library).cordFont(.body).tint(Ink.accents[accent])
        .task(id: revision) { await watchPeople() }
        .task(id: "server-\(revision)") { await watchServers() }
        .onChange(of: snapshot, initial: true) { _, settings in
            book.save()
            sharingAvailable = WidgetStore.save(settings)
            if sharingAvailable { WidgetCenter.shared.reloadAllTimelines() }
        }
        .onChange(of: requestKey) { old, next in
            if old.selected != next.selected || old.activity != next.activity || old.source != next.source ||
                old.current?.target != next.current?.target || old.current?.guildAPI != next.current?.guildAPI ||
                old.other?.id != next.other?.id { library.reset() }
            revision += 1
        }
        .onChange(of: excluded) { _, _ in revision += 1 }
        .onChange(of: selected) { _, _ in revision += 1 }
        .onChange(of: phase) { _, next in
            revision += 1
            if next == .active && !sharingAvailable { sharingAvailable = WidgetStore.save(snapshot) }
            if next == .background {
                if !favorites.isEmpty { library.notifyWidgets(.activity) }
                if book.current != nil { library.notifyWidgets(.servers); library.notifyWidgets(.voice) }
            }
        }
        .sheet(item: $editor) { kind in
            switch kind {
            case .lanyard: LanyardEditor(l: l, book: $book)
            case .friends: LanyardEditor(l: l, book: $book, legacy: book.activity == "legacy")
            case .servers: ServerManager(l: l, book: $book)
            case .add: BotSetup(l: l, book: $book)
            case .inbox: InboxScreen(l: l, book: $book)
            }
        }
    }

    private func watchPeople() async {
        guard phase == .active, selected == .home || selected == .widgets else { return }
        var changed = false
        while !Task.isCancelled {
            await library.refreshPeople(favorites, book.source)
            if favorites.isEmpty || Task.isCancelled { return }
            cacheNames()
            do {
                if changed { library.notifyWidgets(.activity) }
                changed = try await LiveRefresh.wait(book.source, after: library.people.revision,
                    fallback: book.source.isEmpty ? 30 : 5, musicEnds: library.people.musicEnds)
            } catch { return }
        }
    }

    private func watchServers() async {
        guard phase == .active, selected == .servers || selected == .widgets else { return }
        var changed = false
        while !Task.isCancelled {
            await library.refreshServers(book, pair: selected == .widgets)
            guard let record = book.current, !record.shortcut, !Task.isCancelled else { return }
            if let i = book.servers.firstIndex(where: { $0.id == record.id }),
               let server = library.servers.first, server.supportsFavorites {
                let names = FavoriteName.collect(favorites: record.favorites, members: server.members, people: ActivityList(profiles: []))
                book.servers[i].names.merge(names) { old, new in FavoriteName(display: new.display, username: old.username) }
            }
            do {
                if changed { library.notifyWidgets(.servers); library.notifyWidgets(.voice) }
                changed = try await LiveRefresh.wait(record.guildAPI, after: library.servers.first?.revision,
                    fallback: record.guildAPI.isEmpty ? 60 : 8, musicEnds: library.servers.first?.musicEnds ?? [])
            } catch { return }
        }
    }
}
