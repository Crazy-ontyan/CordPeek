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
        WidgetCenter.shared.reloadTimelines(ofKind: activity ? "PeekActivity" : "DiscordPeek")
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
    @Parameter(title: "Server ID or link") var target: String?
    @Parameter(title: "Display name") var label: String?
    @Parameter(title: "Shortcut only", default: false) var shortcut: Bool
    @Parameter(title: "Name filter (large)") var filter: String?
    @Parameter(title: "Two servers (small)", default: false) var pair: Bool
    @Parameter(title: "Second server ID or link") var another: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
}

struct Entry: TimelineEntry {
    let date: Date
    let item: Peek
    let second: Peek
    let layout: PeekLayout
    let language: DisplayLanguage
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, item: .sample, second: .second,
              layout: context.family == .systemSmall ? .banner : .voice, language: .system)
    }
    func snapshot(for configuration: Options, in context: Context) async -> Entry {
        let layout: PeekLayout = context.family == .systemLarge ? .roster : context.family == .systemMedium ? .voice : configuration.pair ? .pair : .banner
        let input = WidgetInput(configuration.target ?? "")
        if context.isPreview && input.target.isEmpty {
            return Entry(date: .now, item: .rosterDemo, second: .second, layout: layout, language: configuration.language)
        }
        let first = await Peek.load(input.target, label: configuration.label ?? "",
                                    shortcut: configuration.shortcut, voiceMode: layout == .voice, roster: layout == .roster, filter: configuration.filter ?? "", source: input.source)
        var second = Peek(name: "CordPeek", notice: .setup)
        if layout == .pair {
            if let raw = configuration.another, !raw.isEmpty {
                let other = WidgetInput(raw)
                second = await Peek.load(other.target, label: "", shortcut: configuration.shortcut, source: other.source)
            } else if !first.demo { second = Peek(name: "Discord", notice: .invalid) }
        }
        return Entry(date: .now, item: first, second: second, layout: layout, language: configuration.language)
    }
    func timeline(for configuration: Options, in context: Context) async -> Timeline<Entry> {
        let entry = await snapshot(for: configuration, in: context)
        let input = WidgetInput(configuration.target ?? "")
        let delay: TimeInterval = input.source.isEmpty ? 1200 : 300
        return Timeline(entries: [entry], policy: configuration.shortcut ? .never : .after(entry.date.addingTimeInterval(delay)))
    }
}

struct PeekWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "DiscordPeek", intent: Options.self, provider: Provider()) { entry in
            Card(item: entry.item, second: entry.second, layout: entry.layout, l: entry.language,
                 reload: entry.item.notice == .shortcut ? nil : refreshButton(activity: false, l: entry.language))
                .containerBackground(for: .widget) { panel }
                .widgetURL(entry.item.url)
        }
        .configurationDisplayName("Servers")
        .description("Online members and voice channels")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct Personal: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Activity"
    @Parameter(title: "Discord IDs (large: up to 4, comma-separated)") var user: String?
    @Parameter(title: "Custom API URL (optional)") var source: String?
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
}

struct ActivityEntry: TimelineEntry {
    let date: Date
    let fetched: Date
    let list: ActivityList
    let language: DisplayLanguage
}

struct ActivityProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ActivityEntry {
        ActivityEntry(date: .now, fetched: .now, list: context.family == .systemLarge ? .sample : ActivityList(profiles: [.sample]), language: .system)
    }
    func snapshot(for configuration: Personal, in context: Context) async -> ActivityEntry {
        let input = WidgetInput(configuration.user ?? "", fallback: configuration.source ?? "")
        if context.isPreview && input.target.isEmpty { return placeholder(in: context) }
        let list = await ActivityList.load(input.target, large: context.family == .systemLarge) {
            await Profile.fetch($0, source: input.source)
        }
        return ActivityEntry(date: .now, fetched: .now, list: list, language: configuration.language)
    }
    func timeline(for configuration: Personal, in context: Context) async -> Timeline<ActivityEntry> {
        let first = await snapshot(for: configuration, in: context)
        let changes = first.list.changes(after: first.date).map {
            ActivityEntry(date: $0, fetched: first.fetched, list: first.list, language: first.language)
        }
        let input = WidgetInput(configuration.user ?? "", fallback: configuration.source ?? "")
        let delay: TimeInterval = input.source.isEmpty ? 900 : 300
        return Timeline(entries: [first] + changes, policy: .after(first.date.addingTimeInterval(delay)))
    }
}

struct ActivityContent: View {
    @Environment(\.widgetFamily) var family
    let entry: ActivityEntry
    var body: some View {
        Group {
            if entry.list.profiles.isEmpty {
                VStack(spacing: 8) {
                    Label("CordPeek", systemImage: "person.2.fill").cordFont(.headline)
                    Text(entry.language("長押しして「ウィジェットを編集」からIDを設定", "Hold to edit this widget and enter IDs"))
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
        AppIntentConfiguration(kind: "PeekActivity", intent: Personal.self, provider: ActivityProvider()) {
            ActivityContent(entry: $0)
        }
        .configurationDisplayName("Activity")
        .description("Games and Spotify via CordPeek Bot or Lanyard")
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
