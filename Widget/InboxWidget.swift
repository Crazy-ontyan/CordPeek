import AppIntents
import SwiftUI
import WidgetKit

struct InboxOptions: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Inbox"
    @Parameter(title: "Server") var server: SavedServer?
    @Parameter(title: "Background", default: .discord) var theme: WidgetTheme
    @Parameter(title: "Show update age", default: true) var age: Bool
    @Parameter(title: "Message previews", default: true) var previews: Bool
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage
}

struct InboxEntry: TimelineEntry {
    var date = Date()
    var fetched = Date()
    let feed: InboxFeed
    let language: DisplayLanguage
    var look = WidgetLook()
    var previews = true
    var limit = 3
}
struct InboxProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> InboxEntry {
        InboxEntry(feed: InboxFeed(), language: .system, limit: count(context.family))
    }
    private func count(_ family: WidgetFamily) -> Int {
        family == .systemSmall ? 1 : family == .systemMedium ? 2 : 3
    }
    func snapshot(for configuration: InboxOptions, in context: Context) async -> InboxEntry {
        let settings = WidgetStore.read()
        let snapshot = await InboxSnapshot.load(settings?.book?.servers ?? [], pinned: configuration.server?.id)
        return InboxEntry(fetched: snapshot.fetched, feed: snapshot.feed, language: settings?.displayLanguage(configuration.language) ?? configuration.language,
                          look: WidgetLook(theme: configuration.theme, updated: configuration.age), previews: configuration.previews, limit: count(context.family))
    }
    func timeline(for configuration: InboxOptions, in context: Context) async -> Timeline<InboxEntry> {
        let entry = await snapshot(for: configuration, in: context)
        return Timeline(entries: [entry], policy: .after(entry.fetched.addingTimeInterval(InboxSnapshot.lifetime)))
    }
}

struct InboxWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LiveWidgetKind.inbox.rawValue, intent: InboxOptions.self, provider: InboxProvider()) { entry in
            InboxCard(feed: entry.feed, fetched: entry.fetched, l: entry.language, showText: entry.previews, limit: entry.limit,
                      reload: refreshButton(l: entry.language))
                .environment(\.widgetLook, entry.look)
                .containerBackground(for: .widget) { entry.look.theme.header }
        }.configurationDisplayName("Inbox")
            .description("Posts from selected channels")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}
