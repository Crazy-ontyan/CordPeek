import SwiftUI
import AppIntents

enum WidgetTheme: String, AppEnum, CaseIterable, Identifiable {
    case discord, midnight, blurple, forest, plum, graphite
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Background"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .discord: "Discord", .midnight: "Midnight", .blurple: "Blurple",
        .forest: "Forest", .plum: "Plum", .graphite: "Graphite"
    ]
    var id: String { rawValue }
    var bodyColor: Color {
        switch self {
        case .discord: return surface
        case .midnight: return .black
        case .blurple: return Color(red: 0.21, green: 0.22, blue: 0.45)
        case .forest: return Color(red: 0.07, green: 0.22, blue: 0.20)
        case .plum: return Color(red: 0.28, green: 0.15, blue: 0.29)
        case .graphite: return Color(white: 0.12)
        }
    }
    var header: Color {
        self == .discord ? panel : (self == .midnight ? Color(white: 0.07) : bodyColor.mixBlack)
    }
}

private extension Color {
    var mixBlack: Color {
        // Keep a fully opaque header when WidgetKit removes the container background.
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return Color(red: Double(red) * 0.72, green: Double(green) * 0.72, blue: Double(blue) * 0.72)
    }
}

struct WidgetLook {
    var theme: WidgetTheme = .discord
    var banners = true
    var artwork = true
    var timers = true
    var updated = true
    var activity = true
    var plates = true
    var music: MusicService = .automatic
}

private struct LookKey: EnvironmentKey { static let defaultValue = WidgetLook() }
extension EnvironmentValues {
    var widgetLook: WidgetLook {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

struct UpdateAge: View {
    let fetched: Date
    let l: DisplayLanguage
    @Environment(\.widgetLook) private var look
    var body: some View {
        if look.updated {
            HStack(spacing: 3) {
                Image(systemName: "clock.arrow.circlepath")
                Text(fetched, style: .relative).monospacedDigit()
            }.font(.cord(size: 10)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(.white.opacity(0.83))
                .accessibilityElement(children: .combine)
                .accessibilityHint(l("最終更新からの時間", "Time since last update"))
        }
    }
}

struct Nameplate: View {
    let image: CGImage?
    var opacity: Double = 0.45
    @Environment(\.widgetLook) private var look
    var body: some View {
        if look.plates, let image {
            Color.clear.overlay(alignment: .trailing) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            }.clipped().opacity(opacity)
                .mask(LinearGradient(colors: [.clear, .black.opacity(0.55), .black],
                                     startPoint: .leading, endPoint: .trailing))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
