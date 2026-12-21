import AppIntents
import WidgetKit

/// Widget buttons and Shortcuts share this action. Each widget provider
/// fetches its own selection when WidgetKit reloads its timeline.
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
