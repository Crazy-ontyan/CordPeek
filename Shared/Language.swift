import Foundation
import AppIntents

enum DisplayLanguage: String, AppEnum, CaseIterable, Identifiable {
    case system, ja, en
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Language"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .system: "System", .ja: "日本語", .en: "English"
    ]
    var id: String { rawValue }
    var japanese: Bool {
        self == .ja || (self == .system && Locale.preferredLanguages.first?.hasPrefix("ja") == true)
    }
    func callAsFunction(_ ja: String, _ en: String) -> String { japanese ? ja : en }
    var title: String {
        switch self {
        case .system: return self("自動", "System")
        case .ja: return "日本語"
        case .en: return "English"
        }
    }
}

enum PeekLayout: Int, CaseIterable, Identifiable {
    case banner, pair, voice, roster, inbox
    var id: Int { rawValue }
    var small: Bool { self == .banner || self == .pair }
    func title(_ lang: DisplayLanguage) -> String {
        switch self {
        case .banner: return lang("バナー", "Banner")
        case .pair: return lang("2件", "Pair")
        case .voice: return lang("通話", "Voice")
        case .roster: return lang("一覧", "List")
        case .inbox: return lang("受信箱", "Inbox")
        }
    }
}
