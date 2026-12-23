import AppIntents
import Foundation

struct VoiceChannelChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Voice channel"
    static let defaultQuery = VoiceChannelQuery()
    static let all = VoiceChannelChoice(id: VoiceSelection.all, name: nil)

    let id: String
    let name: String?
    var locked = false
    var duplicate = false

    var displayRepresentation: DisplayRepresentation {
        if id == VoiceSelection.all { return DisplayRepresentation(title: "All voice channels") }
        guard let name else { return DisplayRepresentation(title: "Choose another voice channel") }
        let icon = DisplayRepresentation.Image(systemName: locked ? "lock.fill" : "speaker.wave.2.fill")
        if duplicate {
            return DisplayRepresentation(title: "\(name)", subtitle: "…\(String(id.suffix(6)))", image: icon)
        }
        return DisplayRepresentation(title: "\(name)", image: icon)
    }
}

struct VoiceChannelQuery: EntityStringQuery {
    @IntentParameterDependency<VoiceOptions>(\.$server) var intent

    private func choices() async -> [VoiceChannelChoice] {
        guard let settings = WidgetStore.read()?.scope(intent?.server.id),
              let server = Destination(settings.server(second: false).target)?.server else { return [.all] }
        let channels = await settings.voiceChannels()
        let byName = Dictionary(grouping: channels, by: \.name)
        return [.all] + channels.map { channel in
            VoiceChannelChoice(id: VoiceSelection.identifier(server: server, room: channel.id),
                               name: channel.name, locked: channel.locked == true,
                               duplicate: (byName[channel.name]?.count ?? 0) > 1)
        }
    }

    func suggestedEntities() async throws -> [VoiceChannelChoice] { await choices() }

    func entities(for identifiers: [String]) async throws -> [VoiceChannelChoice] {
        if identifiers.allSatisfy({ $0 == VoiceSelection.all }) { return identifiers.map { _ in .all } }
        let available = await choices()
        return identifiers.map { id in
            available.first { $0.id == id } ?? VoiceChannelChoice(id: id, name: nil)
        }
    }

    func entities(matching string: String) async throws -> [VoiceChannelChoice] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let available = await choices()
        return available.filter {
            query.isEmpty || $0.name?.localizedCaseInsensitiveContains(query) == true ||
                ($0.id == VoiceSelection.all && String(localized: "All voice channels").localizedCaseInsensitiveContains(query))
        }
    }
}
