import AppIntents
import SwiftUI
import WidgetKit

func refreshButton(l: DisplayLanguage) -> AnyView {
    AnyView(
        Button(intent: RefreshWidgetsIntent()) {
            Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                .frame(width: 29, height: 29).background(.white.opacity(0.12), in: Circle())
        }.buttonStyle(.plain).foregroundStyle(.white)
            .accessibilityLabel(l("すべてのウィジェットを更新", "Refresh all widgets"))
    )
}

struct Options: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Servers"
    @Parameter(title: "Sync with App", default: true) var syncWithApp: Bool
    @Parameter(title: "Server") var server: SavedServer?
    @Parameter(title: "Second server") var otherServer: SavedServer?
    @Parameter(title: "Show Second Server", default: false) var showSecond: Bool
    @Parameter(title: "Server ID or link") var target: String?
    @Parameter(title: "Display name") var label: String?
    @Parameter(title: "Shortcut only", default: false) var shortcut: Bool
    @Parameter(title: "Name filter (medium and large)") var filter: String?
    @Parameter(title: "Two servers (small)", default: false) var pair: Bool
    @Parameter(title: "Second server ID or link") var another: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
    @Parameter(title: "Background", default: .discord) var theme: WidgetTheme
    @Parameter(title: "Show update age", default: true) var age: Bool
    @Parameter(title: "Show banners", default: true) var banners: Bool
    @Parameter(title: "Show nameplates", default: true) var plates: Bool
    @Parameter(title: "Show activities", default: true) var activities: Bool
    var look: WidgetLook {
        WidgetLook(theme: theme, banners: banners, updated: age, activity: activities, plates: plates)
    }

    static var parameterSummary: some ParameterSummary {
        When(\.$syncWithApp, .equalTo, true) {
            Switch(.widgetFamily) {
                Case(.systemSmall) {
                    Summary {
                        \.$server
                        \.$pair
                        \.$otherServer
                        \.$syncWithApp
                        \.$theme
                        \.$age
                        \.$banners
                        \.$plates
                        \.$language
                    }
                }
                DefaultCase {
                    Summary {
                        \.$server
                        \.$syncWithApp
                        \.$theme
                        \.$activities
                        \.$age
                        \.$banners
                        \.$plates
                        \.$language
                    }
                }
            }
        } otherwise: {
            Summary {
                \.$syncWithApp
                \.$target
                \.$label
                \.$shortcut
                \.$filter
                \.$pair
                \.$another
                \.$theme
                \.$activities
                \.$age
                \.$banners
                \.$plates
                \.$language
            }
        }
    }
}

struct Entry: TimelineEntry {
    var date: Date
    let item: Peek
    var privateSource = false
    let second: Peek
    let layout: PeekLayout
    let language: DisplayLanguage
    var fetched: Date = .now
    var look = WidgetLook()
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, item: .rosterDemo, second: .second,
              layout: context.family == .systemSmall ? .banner : context.family == .systemMedium ? .compactRoster : .roster,
              language: .system)
    }
    func snapshot(for configuration: Options, in context: Context) async -> Entry {
        let layout: PeekLayout = context.family == .systemLarge ? .roster : context.family == .systemMedium ? .compactRoster : configuration.pair ? .pair : .banner
        let shared = WidgetStore.read()
        let secondOnly = configuration.showSecond && layout != .pair && configuration.server == nil
        let chosen = configuration.server?.id ?? (secondOnly ? shared?.book?.other?.id : nil)
        let settings = configuration.syncWithApp ? shared?.scope(chosen) : nil
        let input = settings?.server(second: secondOnly && settings?.book == nil)
            ?? WidgetInput(configuration.syncWithApp && chosen != nil ? "" : configuration.target ?? "")
        let language = settings?.displayLanguage(configuration.language) ?? configuration.language
        if context.isPreview && input.target.isEmpty {
            return Entry(date: .now, item: .rosterDemo, second: .second, layout: layout, language: language)
        }
        let label = settings.map { secondOnly && $0.book == nil ? "" : $0.label } ?? configuration.label ?? ""
        let shortcut = settings?.shortcut ?? configuration.shortcut
        let filter = settings?.filter ?? configuration.filter ?? ""
        let favorites = Set(settings?.favorites ?? [])
        let first = await Peek.load(input.target, label: label, shortcut: shortcut,
                                    roster: !layout.small, filter: filter, source: input.source, favorites: favorites,
                                    rowLimit: layout == .compactRoster ? 3 : 5)
        var second = Peek(name: "CordPeek", notice: .setup)
        if layout == .pair {
            let alternateID = configuration.otherServer?.id ?? settings?.book?.servers.first {
                $0.id != (chosen ?? settings?.book?.current?.id)
            }?.id
            let alternate = configuration.syncWithApp ? alternateID.flatMap { shared?.scope($0) } : nil
            let other = alternate?.server(second: false) ??
                (alternateID != nil && configuration.syncWithApp ? WidgetInput("") :
                    settings?.server(second: true) ?? WidgetInput(configuration.another ?? ""))
            second = await Peek.load(other.target, label: alternate?.label ?? "",
                                     shortcut: alternate?.shortcut ?? shortcut, source: other.source,
                                     favorites: Set(alternate?.favorites ?? []))
        }
        return Entry(date: .now, item: first, privateSource: !input.source.isEmpty,
                     second: second, layout: layout, language: language, look: configuration.look)
    }
    func timeline(for configuration: Options, in context: Context) async -> Timeline<Entry> {
        let entry = await snapshot(for: configuration, in: context)
        let delay: TimeInterval = entry.privateSource ? 300 : 1200
        let ends = Set(entry.item.rowActivities.values.compactMap(\.end).filter { $0 > entry.date })
        let changes = ends.sorted().map { date in
            var next = entry
            next.date = date
            return next
        }
        let reload = MusicReload.date(fetched: entry.date, regular: entry.date.addingTimeInterval(delay),
                                      ends: entry.item.musicEnds)
        return Timeline(entries: [entry] + changes, policy: .after(reload))
    }
}

struct PeekWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LiveWidgetKind.servers.rawValue, intent: Options.self, provider: Provider()) { entry in
            Card(item: entry.item, second: entry.second, layout: entry.layout, l: entry.language,
                 reload: entry.item.notice == .shortcut ? nil : refreshButton(l: entry.language), date: entry.date, fetched: entry.fetched)
                .environment(\.widgetLook, entry.look)
                .containerBackground(for: .widget) { entry.look.theme.header }
                .privacySensitive(entry.item.channels.contains { $0.locked == true })
                .widgetURL(entry.item.url)
        }
        .configurationDisplayName("Servers")
        .description("Server members and activities")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct Personal: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Activity"
    @Parameter(title: "Sync with App", default: true) var syncWithApp: Bool
    @Parameter(title: "Shuffle favorites (small and medium)", default: false) var shuffle: Bool
    @Parameter(title: "Activity source") var provider: ActivitySource?
    @Parameter(title: "Favorite member") var member: FavoriteMember?
    @Parameter(title: "Position if no name", default: 1) var favoritePosition: Int
    @Parameter(title: "Choose individually", default: false) var chooseIndividually: Bool
    @Parameter(title: "Member 1") var firstMember: FavoriteMember?
    @Parameter(title: "Member 2") var secondMember: FavoriteMember?
    @Parameter(title: "Member 3") var thirdMember: FavoriteMember?
    @Parameter(title: "Member 4") var fourthMember: FavoriteMember?
    @Parameter(title: "Position (group for large)", default: 1) var position: Int
    @Parameter(title: "Discord IDs (large: up to 4, comma-separated)") var user: String?
    @Parameter(title: "Custom API URL (optional)") var source: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
    @Parameter(title: "Background", default: .discord) var theme: WidgetTheme
    @Parameter(title: "Show update age", default: true) var age: Bool
    @Parameter(title: "Show banners", default: true) var banners: Bool
    @Parameter(title: "Show nameplates", default: true) var plates: Bool
    @Parameter(title: "Show artwork", default: true) var artwork: Bool
    @Parameter(title: "Show timers", default: true) var timers: Bool
    @Parameter(title: "Open songs in", default: .automatic) var music: MusicService
    var look: WidgetLook {
        WidgetLook(theme: theme, banners: banners, artwork: artwork, timers: timers,
                   updated: age, plates: plates, music: music)
    }

    static var parameterSummary: some ParameterSummary {
        When(\.$syncWithApp, .equalTo, true) {
            Switch(.widgetFamily) {
                Case(.systemLarge) {
                    When(\.$chooseIndividually, .equalTo, true) {
                        Summary {
                            \.$syncWithApp
                            \.$provider
                            \.$chooseIndividually
                            \.$firstMember
                            \.$secondMember
                            \.$thirdMember
                            \.$fourthMember
                            \.$language
                            \.$theme
                            \.$age
                            \.$banners
                            \.$plates
                            \.$artwork
                            \.$timers
                            \.$music
                        }
                    } otherwise: {
                        Summary {
                            \.$syncWithApp
                            \.$provider
                            \.$chooseIndividually
                            \.$position
                            \.$language
                            \.$theme
                            \.$age
                            \.$banners
                            \.$plates
                            \.$artwork
                            \.$timers
                            \.$music
                        }
                    }
                }
                DefaultCase {
                    When(\.$shuffle, .equalTo, true) {
                        Summary {
                            \.$syncWithApp
                            \.$provider
                            \.$shuffle
                            \.$language
                            \.$theme
                            \.$age
                            \.$banners
                            \.$plates
                            \.$artwork
                            \.$timers
                            \.$music
                        }
                    } otherwise: {
                        Summary {
                            \.$syncWithApp
                            \.$provider
                            \.$shuffle
                            \.$member
                            \.$favoritePosition
                            \.$language
                            \.$theme
                            \.$age
                            \.$banners
                            \.$plates
                            \.$artwork
                            \.$timers
                            \.$music
                        }
                    }
                }
            }
        } otherwise: {
            Summary {
                \.$syncWithApp
                \.$user
                \.$source
                \.$language
                \.$theme
                \.$age
                \.$banners
                \.$plates
                \.$artwork
                \.$timers
                \.$music
            }
        }
    }
}

struct ActivityEntry: TimelineEntry {
    let date: Date
    let fetched: Date
    let list: ActivityList
    let language: DisplayLanguage
    var privateSource = false
    var linked = false
    var needsSelection = false
    var missingPosition = false
    var look = WidgetLook()
}

struct ActivityProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ActivityEntry {
        ActivityEntry(date: .now, fetched: .now, list: context.family == .systemLarge ? .sample : ActivityList(profiles: [.sample]), language: .system)
    }
    func snapshot(for configuration: Personal, in context: Context) async -> ActivityEntry {
        let settings = configuration.syncWithApp ? WidgetStore.read()?.scope(configuration.provider?.id, forActivity: true) : nil
        let large = context.family == .systemLarge
        let selected = large || configuration.shuffle ? nil : configuration.member?.id
        let individual = large && configuration.syncWithApp && configuration.chooseIndividually
        let picks: [String]? = individual
            ? [configuration.firstMember, configuration.secondMember,
               configuration.thirdMember, configuration.fourthMember].compactMap { $0?.id }
            : nil
        let position = large ? configuration.position : (configuration.shuffle ? 1 : configuration.favoritePosition)
        let input = settings?.activity(large: large, position: position,
                                       memberID: selected, largeMemberIDs: picks)
            ?? (individual || (configuration.syncWithApp && configuration.provider != nil) ? WidgetInput("") : WidgetInput(configuration.user ?? "", fallback: configuration.source ?? ""))
        if context.isPreview && input.target.isEmpty { return placeholder(in: context) }
        let list = await ActivityList.load(input.target, large: context.family == .systemLarge) {
            await Profile.fetch($0, source: input.source)
        }
        return ActivityEntry(date: .now, fetched: .now, list: list,
                             language: settings?.displayLanguage(configuration.language) ?? configuration.language,
                             privateSource: !input.source.isEmpty, linked: settings != nil,
                             needsSelection: settings != nil && (individual || selected != nil) && input.target.isEmpty,
                             missingPosition: settings != nil && !large && selected == nil && position != 1 && input.target.isEmpty,
                             look: configuration.look)
    }
    private func entries(_ first: ActivityEntry, until next: Date = .distantFuture) -> [ActivityEntry] {
        let changes = first.list.changes(after: first.date).filter { $0 < next }.map {
            ActivityEntry(date: $0, fetched: first.fetched, list: first.list, language: first.language,
                          privateSource: first.privateSource, linked: first.linked, look: first.look)
        }
        return [first] + changes
    }

    private func shuffled(_ settings: WidgetSettings, language: DisplayLanguage, look: WidgetLook) async -> Timeline<ActivityEntry> {
        let priorities = await settings.favoritePriorities()
        let key = "CordPeek.favoriteRotation.v2." + settings.source + "|" + settings.first
        let defaults = UserDefaults.standard
        let previous = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FavoriteRotation.self, from: $0) }
        let now = Date()
        let cycle = FavoriteRotation.cycle(favorites: settings.favorites, priorities: priorities,
                                           at: now, previous: previous)
        if let encoded = try? JSONEncoder().encode(cycle) { defaults.set(encoded, forKey: key) }
        let order = cycle.upcoming(at: now, count: FavoriteRotation.slots + 1)
        let ids = ActivityList.ids(order.joined(separator: ","))
        let batch = await ActivityList.loadFavorites(ids) { await Profile.fetch($0, source: settings.source) }
        let byID = Dictionary(uniqueKeysWithValues: zip(ids, batch.profiles))
        // Skip unavailable members if another favorite has a usable profile.
        let fetched = Date()
        let remaining = cycle.upcoming(at: fetched)
        let valid = remaining.filter { byID[$0]?.presence != nil }
        let choices = valid.isEmpty ? remaining : valid
        let turn = cycle.nextSwitch(after: fetched)
        var timeline: [ActivityEntry] = []
        var musicEnds: [Date] = []
        for i in 0..<FavoriteRotation.slots {
            let date = i == 0 ? fetched : turn.addingTimeInterval(Double(i - 1) * FavoriteRotation.interval)
            let profile = choices.isEmpty ? Profile(problem: .invalid) : (byID[choices[i % choices.count]] ?? Profile(problem: .failed))
            let entry = ActivityEntry(date: date, fetched: fetched, list: ActivityList(profiles: [profile]),
                                      language: settings.displayLanguage(language),
                                      privateSource: !settings.source.isEmpty, linked: true, look: look)
            let end = i + 1 == FavoriteRotation.slots ? Date.distantFuture : turn.addingTimeInterval(Double(i) * FavoriteRotation.interval)
            musicEnds += entry.list.musicEnds.filter { (i == 0 || $0 > date) && $0 < end }
            timeline.append(contentsOf: entries(entry, until: end))
        }
        let regular = settings.source.isEmpty ? fetched.addingTimeInterval(900) : turn
        let reload = MusicReload.date(fetched: fetched, regular: regular, ends: musicEnds)
        return Timeline(entries: timeline, policy: .after(reload))
    }

    func timeline(for configuration: Personal, in context: Context) async -> Timeline<ActivityEntry> {
        if context.family != .systemLarge, configuration.syncWithApp, configuration.shuffle,
           let settings = WidgetStore.read()?.scope(configuration.provider?.id, forActivity: true), settings.favorites.count > 1 {
            return await shuffled(settings, language: configuration.language, look: configuration.look)
        }
        let first = await snapshot(for: configuration, in: context)
        let delay: TimeInterval = first.privateSource ? 300 : 900
        let reload = MusicReload.date(fetched: first.fetched, regular: first.fetched.addingTimeInterval(delay),
                                      ends: first.list.musicEnds)
        return Timeline(entries: entries(first), policy: .after(reload))
    }
}

struct ActivityContent: View {
    @Environment(\.widgetFamily) var family
    let entry: ActivityEntry
    var body: some View {
        Group {
            if family == .accessoryRectangular || family == .accessoryInline || family == .accessoryCircular {
                LockActivity(entry: entry, family: family).privacySensitive()
            } else if entry.missingPosition {
                Label(entry.language("この順番にお気に入りがいません。番号を変更してください。",
                                     "No favorite here. Choose another position."),
                      systemImage: "list.number")
                    .cordFont(.subheadline).foregroundStyle(.white).padding()
            } else if entry.needsSelection && family == .systemLarge {
                Label(entry.language("「ウィジェットを編集」でお気に入りから最大4人を選択",
                                     "Choose up to four favorites in Edit Widget"),
                      systemImage: "person.2.fill")
                    .cordFont(.headline).foregroundStyle(.white).padding()
            } else if entry.needsSelection {
                Label(entry.language("ウィジェットを編集して選び直す", "Edit Widget to choose another favorite"),
                      systemImage: "person.crop.circle.badge.questionmark")
                    .cordFont(.headline).foregroundStyle(.white).padding()
            } else if entry.list.profiles.isEmpty {
                VStack(spacing: 8) {
                    Label("CordPeek", systemImage: "person.2.fill").cordFont(.headline)
                    Text(entry.linked ? entry.language("アプリでお気に入りを追加", "Add favorites in CordPeek") :
                        entry.language("アプリを開いて連携を確認", "Open CordPeek to check sharing"))
                        .cordFont(.caption).multilineTextAlignment(.center)
                }.foregroundStyle(.white).padding()
            } else if family == .systemLarge {
                ActivityListCard(list: entry.list, l: entry.language, date: entry.date, fetched: entry.fetched,
                                 reload: refreshButton(l: entry.language))
            } else if let first = entry.list.profiles.first {
                ActivityCard(profile: first, l: entry.language, date: entry.date,
                             fetched: entry.fetched, compact: family == .systemSmall,
                             reload: refreshButton(l: entry.language))
            }
        }.environment(\.widgetLook, entry.look)
            .containerBackground(for: .widget) { entry.look.theme.header }
            .widgetURL(family == .systemSmall || family == .accessoryRectangular || family == .accessoryInline
                       ? entry.list.profiles.first?.presence?.display(at: entry.date, limit: 2).tracks.first?.link(entry.look.music) : nil)
    }
}

private struct LockActivity: View {
    let entry: ActivityEntry
    let family: WidgetFamily
    var body: some View {
        let p = entry.list.profiles.first?.presence
        let visible = p?.display(at: entry.date, limit: 1)
        let game = visible?.games.first
        let song = visible?.tracks.first
        let name = p?.discord_user.global_name ?? p?.discord_user.username ?? "CordPeek"
        let fallback = p == nil ? entry.language("アプリで設定", "Open CordPeek") : statusText(p?.discord_status, entry.language)
        let detail = game?.name ?? song?.summary ?? visible?.other.first?.summary ?? fallback
        let symbol = game != nil ? "gamecontroller.fill" : (song != nil ? "music.note" : "person.fill")
        switch family {
        case .accessoryInline:
            Label("\(name) · \(detail)", systemImage: symbol)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: symbol)
                    Text(String(name.prefix(3))).font(.caption.bold()).lineLimit(1)
                }
            }.accessibilityLabel(Text("\(name) \(detail)"))
        default:
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).widgetAccentable()
                Label(detail, systemImage: symbol).font(.caption)
                if entry.look.timers, let start = game?.timestamps?.begin, start <= entry.date {
                    Text(start, style: .timer).font(.caption.monospacedDigit())
                } else if entry.look.updated { Text(entry.fetched, style: .relative).font(.caption2) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 3).lineLimit(1)
        }
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LiveWidgetKind.activity.rawValue, intent: Personal.self, provider: ActivityProvider()) {
            ActivityContent(entry: $0)
        }
        .configurationDisplayName("Activity")
        .description("Games and music via CordPeek Bot or Lanyard")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

@main
struct PeekBundle: WidgetBundle {
    var body: some Widget {
        ActivityWidget()
        PeekWidget()
        VoiceWidget()
        InboxWidget()
    }
}
