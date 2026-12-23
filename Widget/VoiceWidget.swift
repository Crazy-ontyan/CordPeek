import SwiftUI
import AppIntents
import WidgetKit

struct VoiceOptions: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Voice"
    @Parameter(title: "Server") var server: SavedServer?
    @Parameter(title: "Voice channel") var channel: VoiceChannelChoice?
    // Preserve the stored identifier on widgets installed before the name picker.
    @Parameter(title: "Voice channel ID (optional)") var room: String?
    @Parameter(title: "Background", default: .discord) var theme: WidgetTheme
    @Parameter(title: "Show update age", default: true) var age: Bool
    @Parameter(title: "Show banners", default: true) var banners: Bool
    @Parameter(title: "Show nameplates", default: true) var plates: Bool
    @Parameter(title: "Language", default: .system) var language: DisplayLanguage

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$server
            \.$channel
            \.$theme
            \.$age
            \.$banners
            \.$plates
            \.$language
        }
    }
}

struct VoiceEntry: TimelineEntry {
    var date = Date()
    let server: Peek
    let limit: Int
    let language: DisplayLanguage
    var look = WidgetLook()
}

struct VoiceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VoiceEntry {
        var demo = Peek.rosterDemo
        demo.rows = demo.voiceParticipants()
        return VoiceEntry(server: demo, limit: context.family == .systemSmall ? 2 : 3, language: .system)
    }

    func snapshot(for configuration: VoiceOptions, in context: Context) async -> VoiceEntry {
        let settings = WidgetStore.read()?.scope(configuration.server?.id)
        if context.isPreview && settings == nil { return placeholder(in: context) }
        let limit = context.family == .systemSmall ? 2 : context.family == .systemLarge ? 7 : 3
        let server = await settings?.voice(room: configuration.room, selection: configuration.channel?.id, limit: limit)
            ?? Peek(name: "CordPeek", notice: .setup)
        return VoiceEntry(server: server, limit: limit,
                          language: settings?.displayLanguage(configuration.language) ?? configuration.language,
                          look: WidgetLook(theme: configuration.theme, banners: configuration.banners,
                                           updated: configuration.age, plates: configuration.plates))
    }
    func timeline(for configuration: VoiceOptions, in context: Context) async -> Timeline<VoiceEntry> {
        let item = await snapshot(for: configuration, in: context)
        return Timeline(entries: [item], policy: .after(item.date.addingTimeInterval(300)))
    }
}

struct VoiceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LiveWidgetKind.voice.rawValue, intent: VoiceOptions.self, provider: VoiceProvider()) { entry in
            VoiceCard(server: entry.server, l: entry.language, fetched: entry.date, limit: entry.limit,
                      reload: refreshButton(l: entry.language))
                .environment(\.widgetLook, entry.look)
                .containerBackground(for: .widget) { entry.look.theme.header }
                .widgetURL(entry.server.url)
        }.configurationDisplayName("Voice")
            .description("Members in voice channels")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}
