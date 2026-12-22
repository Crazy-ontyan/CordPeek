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

struct ServerQuery: EntityQuery {
    func suggestedEntities() async throws -> [SavedServer] {
        WidgetStore.read()?.book?.servers.map { SavedServer(id: $0.id, name: $0.name) } ?? []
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

struct SourceQuery: EntityQuery {
    func suggestedEntities() async throws -> [ActivitySource] {
        let bots = WidgetStore.read()?.book?.servers.filter(\.bot) ?? []
        return [ActivitySource(id: "lanyard", name: "Lanyard")] + bots.map { ActivitySource(id: $0.id, name: $0.name) }
    }
    func entities(for identifiers: [String]) async throws -> [ActivitySource] {
        let sources = try await suggestedEntities()
        return identifiers.map { id in sources.first { $0.id == id } ?? ActivitySource(id: id, name: nil) }
    }
}
