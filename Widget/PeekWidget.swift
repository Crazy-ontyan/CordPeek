import AppIntents
import SwiftUI
import WidgetKit

struct RefreshCordPeek: AppIntent {
    static var title: LocalizedStringResource = "Refresh"
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Activity") var activity: Bool

    init() { activity = true }
    init(activity: Bool) { self.activity = activity }

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: (activity ? LiveWidgetKind.activity : .servers).rawValue)
        return .result()
    }
}

private func refreshButton(activity: Bool, l: DisplayLanguage) -> AnyView {
    AnyView(
        Button(intent: RefreshCordPeek(activity: activity)) {
            Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                .frame(width: 29, height: 29).background(.white.opacity(0.12), in: Circle())
        }.buttonStyle(.plain).foregroundStyle(.white)
            .accessibilityLabel(l("更新", "Refresh"))
    )
}

struct Options: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Servers"
    @Parameter(title: "Sync with App", default: true) var syncWithApp: Bool
    @Parameter(title: "Show Second Server", default: false) var showSecond: Bool
    @Parameter(title: "Server ID or link") var target: String?
    @Parameter(title: "Display name") var label: String?
    @Parameter(title: "Shortcut only", default: false) var shortcut: Bool
    @Parameter(title: "Name filter (medium and large)") var filter: String?
    @Parameter(title: "Two servers (small)", default: false) var pair: Bool
    @Parameter(title: "Second server ID or link") var another: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
}

struct Entry: TimelineEntry {
    var date: Date
    let item: Peek
    var privateSource = false
    let second: Peek
    let layout: PeekLayout
    let language: DisplayLanguage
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
        let settings = configuration.syncWithApp ? shared : nil
        let secondOnly = configuration.showSecond && layout != .pair
        let input = settings?.server(second: secondOnly) ?? WidgetInput(configuration.target ?? "")
        let language = settings?.displayLanguage(configuration.language) ?? configuration.language
        if context.isPreview && input.target.isEmpty {
            return Entry(date: .now, item: .rosterDemo, second: .second, layout: layout, language: language)
        }
        let label = settings.map { secondOnly ? "" : $0.label } ?? configuration.label ?? ""
        let shortcut = settings?.shortcut ?? configuration.shortcut
        let filter = settings?.filter ?? configuration.filter ?? ""
        let favorites = Set(shared?.favorites ?? [])
        let first = await Peek.load(input.target, label: label, shortcut: shortcut,
                                    roster: !layout.small, filter: filter, source: input.source, favorites: favorites,
                                    rowLimit: layout == .compactRoster ? 3 : 5)
        var second = Peek(name: "CordPeek", notice: .setup)
        if layout == .pair {
            let other = settings?.server(second: true) ?? WidgetInput(configuration.another ?? "")
            second = await Peek.load(other.target, label: "", shortcut: shortcut, source: other.source, favorites: favorites)
        }
        return Entry(date: .now, item: first, privateSource: !input.source.isEmpty,
                     second: second, layout: layout, language: language)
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
                 reload: entry.item.notice == .shortcut ? nil : refreshButton(activity: false, l: entry.language), date: entry.date)
                .containerBackground(for: .widget) { panel }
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
    @Parameter(title: "Favorite member") var member: FavoriteMember?
    @Parameter(title: "Choose individually", default: false) var chooseIndividually: Bool
    @Parameter(title: "Member 1") var firstMember: FavoriteMember?
    @Parameter(title: "Member 2") var secondMember: FavoriteMember?
    @Parameter(title: "Member 3") var thirdMember: FavoriteMember?
    @Parameter(title: "Member 4") var fourthMember: FavoriteMember?
    @Parameter(title: "Position (group for large)", default: 1) var position: Int
    @Parameter(title: "Discord IDs (large: up to 4, comma-separated)") var user: String?
    @Parameter(title: "Custom API URL (optional)") var source: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage

    static var parameterSummary: some ParameterSummary {
        When(\.$syncWithApp, .equalTo, true) {
            Switch(.widgetFamily) {
                Case(.systemLarge) {
                    When(\.$chooseIndividually, .equalTo, true) {
                        Summary {
                            \.$syncWithApp
                            \.$chooseIndividually
                            \.$firstMember
                            \.$secondMember
                            \.$thirdMember
                            \.$fourthMember
                            \.$language
                        }
                    } otherwise: {
                        Summary {
                            \.$syncWithApp
                            \.$chooseIndividually
                            \.$position
                            \.$language
                        }
                    }
                }
                DefaultCase {
                    When(\.$shuffle, .equalTo, true) {
                        Summary {
                            \.$syncWithApp
                            \.$shuffle
                            \.$language
                        }
                    } otherwise: {
                        Summary {
                            \.$syncWithApp
                            \.$shuffle
                            \.$member
                            \.$language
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
}

struct ActivityProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ActivityEntry {
        ActivityEntry(date: .now, fetched: .now, list: context.family == .systemLarge ? .sample : ActivityList(profiles: [.sample]), language: .system)
    }
    func snapshot(for configuration: Personal, in context: Context) async -> ActivityEntry {
        let settings = configuration.syncWithApp ? WidgetStore.read() : nil
        let large = context.family == .systemLarge
        let selected = large || configuration.shuffle ? nil : configuration.member?.id
        let individual = large && configuration.syncWithApp && configuration.chooseIndividually
        let picks: [String]? = individual
            ? [configuration.firstMember, configuration.secondMember,
               configuration.thirdMember, configuration.fourthMember].compactMap { $0?.id }
            : nil
        let input = settings?.activity(large: large, position: configuration.position,
                                       memberID: selected, largeMemberIDs: picks)
            ?? (individual ? WidgetInput("") : WidgetInput(configuration.user ?? "", fallback: configuration.source ?? ""))
        if context.isPreview && input.target.isEmpty { return placeholder(in: context) }
        let list = await ActivityList.load(input.target, large: context.family == .systemLarge) {
            await Profile.fetch($0, source: input.source)
        }
        return ActivityEntry(date: .now, fetched: .now, list: list,
                             language: settings?.displayLanguage(configuration.language) ?? configuration.language,
                             privateSource: !input.source.isEmpty, linked: settings != nil,
                             needsSelection: settings != nil && (individual || selected != nil) && input.target.isEmpty)
    }
    private func entries(_ first: ActivityEntry, until next: Date = .distantFuture) -> [ActivityEntry] {
        let changes = first.list.changes(after: first.date).filter { $0 < next }.map {
            ActivityEntry(date: $0, fetched: first.fetched, list: first.list, language: first.language,
                          privateSource: first.privateSource, linked: first.linked)
        }
        return [first] + changes
    }

    private func shuffled(_ settings: WidgetSettings, language: DisplayLanguage) async -> Timeline<ActivityEntry> {
        let online = await settings.onlineIDs()
        let key = "CordPeek.favoriteRotation.v1"
        let defaults = UserDefaults.standard
        let previous = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FavoriteRotation.self, from: $0) }
        let now = Date()
        let cycle = FavoriteRotation.cycle(favorites: settings.favorites, online: online,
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
                                      privateSource: !settings.source.isEmpty, linked: true)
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
           let settings = WidgetStore.read(), settings.favorites.count > 1 {
            return await shuffled(settings, language: configuration.language)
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
            if entry.needsSelection && family == .systemLarge {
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
                                 reload: refreshButton(activity: true, l: entry.language))
            } else if let first = entry.list.profiles.first {
                ActivityCard(profile: first, l: entry.language, date: entry.date,
                             fetched: entry.fetched, compact: family == .systemSmall,
                             reload: refreshButton(activity: true, l: entry.language))
            }
        }.containerBackground(for: .widget) { panel }
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LiveWidgetKind.activity.rawValue, intent: Personal.self, provider: ActivityProvider()) {
            ActivityContent(entry: $0)
        }
        .configurationDisplayName("Activity")
        .description("Games and music via CordPeek Bot or Lanyard")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct InboxOptions: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Inbox demo"
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
}
struct InboxProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, item: .sample, second: .second, layout: .inbox, language: .system)
    }
    func snapshot(for configuration: InboxOptions, in context: Context) async -> Entry {
        Entry(date: .now, item: .sample, second: .second, layout: .inbox, language: configuration.language)
    }
    func timeline(for configuration: InboxOptions, in context: Context) async -> Timeline<Entry> {
        let entry = await snapshot(for: configuration, in: context)
        return Timeline(entries: [entry], policy: .never)
    }
}
struct InboxWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PeekInbox", intent: InboxOptions.self, provider: InboxProvider()) { entry in
            Card(item: .sample, layout: .inbox, l: entry.language).containerBackground(for: .widget) { panel }
        }
        .configurationDisplayName("Inbox demo")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct PeekBundle: WidgetBundle {
    var body: some Widget {
        ActivityWidget()
        PeekWidget()
        InboxWidget()
    }
}
