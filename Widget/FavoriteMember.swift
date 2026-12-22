import AppIntents
import Foundation

struct FavoriteMember: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Favorite"
    static var defaultQuery = FavoriteMemberQuery()

    let id: String
    let name: FavoriteName?
    let removed: Bool

    var displayRepresentation: DisplayRepresentation {
        if removed { return DisplayRepresentation(title: "Choose another favorite") }
        guard let name else {
            return DisplayRepresentation(title: "Favorite · …\(String(id.suffix(4)))")
        }
        let detail = name.username.map { "@\($0)" } ?? "…\(id.suffix(4))"
        return DisplayRepresentation(title: "\(name.display)", subtitle: "\(detail)")
    }
}

/// Resolve locally so opening Edit Widget works without a connection to the bot.
struct FavoriteMemberQuery: EntityStringQuery {
    @IntentParameterDependency<Personal>(\.$provider) var intent

    private func choices() -> [FavoriteMember] {
        guard let settings = WidgetStore.read()?.scope(intent?.provider?.id, forActivity: true) else { return [] }
        return settings.favorites.filter(Profile.validID).map {
            FavoriteMember(id: $0, name: settings.names?[$0], removed: false)
        }
    }

    func suggestedEntities() async throws -> [FavoriteMember] { choices() }

    func entities(for identifiers: [String]) async throws -> [FavoriteMember] {
        let favorites = choices()
        return identifiers.filter(Profile.validID).map { id in
            favorites.first { $0.id == id } ?? FavoriteMember(id: id, name: nil, removed: true)
        }
    }

    func entities(matching string: String) async throws -> [FavoriteMember] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return choices().filter {
            query.isEmpty || $0.name?.display.localizedCaseInsensitiveContains(query) == true ||
            ("@" + ($0.name?.username ?? "")).localizedCaseInsensitiveContains(query)
        }
    }
}
