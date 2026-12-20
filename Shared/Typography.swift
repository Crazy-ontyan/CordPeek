import SwiftUI
import UIKit

extension Font {
    // Keep the system face for Latin text and numbers. Prefer Japanese forms of
    // shared CJK characters even when the phone's preferred language is English.
    static func cord(size: CGFloat, weight: UIFont.Weight = .regular) -> Font {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        let w: Int
        switch weight {
        case .black, .heavy: w = 8
        case .bold, .semibold: w = 6
        case .medium: w = 5
        default: w = 3
        }
        guard let japanese = UIFont(name: "HiraginoSans-W\(w)", size: size)
            ?? UIFont(name: w >= 6 ? "HiraKakuProN-W6" : "HiraKakuProN-W3", size: size)
        else { return Font(system) }
        let base = system.fontDescriptor
        let original = base.object(forKey: .cascadeList) as? [UIFontDescriptor] ?? []
        let descriptor = base.addingAttributes([.cascadeList: [japanese.fontDescriptor] + original])
        return Font(UIFont(descriptor: descriptor, size: size))
    }
}

private struct CordTypography: ViewModifier {
    @ScaledMetric private var size: CGFloat
    @Environment(\.legibilityWeight) private var legibility
    let weight: UIFont.Weight

    init(style: Font.TextStyle, weight: UIFont.Weight?) {
        let base: CGFloat
        switch style {
        case .largeTitle: base = 34
        case .title: base = 28
        case .title2: base = 22
        case .title3: base = 20
        case .callout: base = 16
        case .subheadline: base = 15
        case .footnote: base = 13
        case .caption: base = 12
        case .caption2: base = 11
        default: base = 17
        }
        self.weight = weight ?? (style == .headline ? .semibold : .regular)
        _size = ScaledMetric(wrappedValue: base, relativeTo: style)
    }

    func body(content: Content) -> some View {
        let strong = legibility == .bold && weight.rawValue < UIFont.Weight.bold.rawValue
        return content.font(.cord(size: size, weight: strong ? .bold : weight))
    }
}

extension View {
    func cordFont(_ style: Font.TextStyle, weight: UIFont.Weight? = nil) -> some View {
        modifier(CordTypography(style: style, weight: weight))
    }
}
