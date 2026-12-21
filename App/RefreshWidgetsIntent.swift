import AppIntents
import WidgetKit

/// The widget providers read their own selections and fetch fresh data.
/// Shortcuts needs neither a member ID nor access to the bot connection.
struct RefreshWidgetsIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh CordPeek Widgets"
    static let description = IntentDescription("Request an update for Activity and Servers widgets without opening CordPeek.")
    static var isDiscoverable: Bool { true }
    static var openAppWhenRun: Bool { false }

    func perform() async throws -> some IntentResult {
        for kind in LiveWidgetKind.allCases {
            WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue)
        }
        return .result()
    }
}
