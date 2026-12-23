import AppIntents
import Foundation

struct SavedServer: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Server"
    static let defaultQuery = ServerQuery()
    let id: String
    let name: String?
    var displayRepresentation: DisplayRepresentation {
        guard let name else { return DisplayRepresentation(title: "Select another server") }
        return DisplayRepresentation(title: "\(name)")
    }
}

private extension ServerRecord {
    func pickerName(in servers: [ServerRecord]) -> String {
        guard servers.contains(where: { $0.id != id && $0.name == name }) else { return name }
        let suffix = servers.contains { $0.id != id && $0.guild == guild } ? (bot ? "Bot" : "Discord") : "…" + String(guild.suffix(5))
        return name + " · " + suffix
    }
}

struct ServerQuery: EntityStringQuery {
    func suggestedEntities() async throws -> [SavedServer] {
        let servers = WidgetStore.read()?.book?.servers ?? []
        return servers.map { SavedServer(id: $0.id, name: $0.pickerName(in: servers)) }
    }
    func entities(matching string: String) async throws -> [SavedServer] {
        let term = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await suggestedEntities().filter { term.isEmpty || $0.name?.localizedCaseInsensitiveContains(term) == true }
    }

    func entities(for identifiers: [String]) async throws -> [SavedServer] {
        let servers = try await suggestedEntities()
        return identifiers.map { id in servers.first { $0.id == id } ?? SavedServer(id: id, name: nil) }
    }
}

struct ActivitySource: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity source"
    static let defaultQuery = SourceQuery()
    let id: String
    let name: String?
    var displayRepresentation: DisplayRepresentation {
        guard let name else { return DisplayRepresentation(title: "Select another server") }
        return DisplayRepresentation(title: "\(name)")
    }
}

struct SourceQuery: EntityStringQuery {
    func suggestedEntities() async throws -> [ActivitySource] {
        let bots = WidgetStore.read()?.book?.servers.filter(\.bot) ?? []
        return [ActivitySource(id: "lanyard", name: "Lanyard")] + bots.map { ActivitySource(id: $0.id, name: $0.pickerName(in: bots)) }
    }
    func entities(matching string: String) async throws -> [ActivitySource] {
        let term = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await suggestedEntities().filter { term.isEmpty || $0.name?.localizedCaseInsensitiveContains(term) == true }
    }

    func entities(for identifiers: [String]) async throws -> [ActivitySource] {
        let sources = try await suggestedEntities()
        return identifiers.map { id in sources.first { $0.id == id } ?? ActivitySource(id: id, name: nil) }
    }
}
