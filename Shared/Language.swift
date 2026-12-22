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

func statusText(_ status: String?, _ l: DisplayLanguage) -> String {
    switch status {
    case "online": return l("オンライン", "Online")
    case "idle": return l("退席中", "Idle")
    case "dnd": return l("取り込み中", "Do Not Disturb")
    default: return l("オフライン", "Offline")
    }
}

enum PeekLayout: Int, CaseIterable, Identifiable {
    case banner, pair, compactRoster, roster, inbox
    var id: Int { rawValue }
    var small: Bool { self == .banner || self == .pair }
    func title(_ lang: DisplayLanguage) -> String {
        switch self {
        case .banner: return lang("バナー", "Banner")
        case .pair: return lang("2件", "Pair")
        case .compactRoster: return lang("一覧・中", "Medium")
        case .roster: return lang("一覧・大", "Large")
        case .inbox: return lang("受信箱", "Inbox")
        }
    }
}

enum MusicService: String, AppEnum, CaseIterable {
    case automatic, spotify, apple, youtube
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Open songs in"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "Automatic", .spotify: "Spotify", .apple: "Apple Music", .youtube: "YouTube Music"
    ]
}
