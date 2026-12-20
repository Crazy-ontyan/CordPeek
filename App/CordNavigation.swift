import SwiftUI

enum CordTab: Int, CaseIterable, Identifiable {
    case home, servers, widgets, settings
    var id: Int { rawValue }

    func title(_ language: DisplayLanguage) -> String {
        switch self {
        case .home: return language("ホーム", "Home")
        case .servers: return language("サーバー", "Servers")
        case .widgets: return language("ウィジェット", "Widgets")
        case .settings: return language("設定", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .servers: return "server.rack"
        case .widgets: return "square.grid.2x2.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct CordNavigation<Screen: View>: View {
    @Binding var selection: CordTab
    let language: DisplayLanguage
    @ViewBuilder let screen: (CordTab) -> Screen

    var body: some View {
        if #available(iOS 26.0, *) {
            // Let the system own glass, touch tracking and selection physics.
            TabView(selection: $selection) {
                Tab(CordTab.home.title(language), systemImage: CordTab.home.symbol, value: CordTab.home) { screen(.home) }
                Tab(CordTab.servers.title(language), systemImage: CordTab.servers.symbol, value: CordTab.servers) { screen(.servers) }
                Tab(CordTab.widgets.title(language), systemImage: CordTab.widgets.symbol, value: CordTab.widgets) { screen(.widgets) }
                Tab(CordTab.settings.title(language), systemImage: CordTab.settings.symbol, value: CordTab.settings) { screen(.settings) }
            }
            .tabBarMinimizeBehavior(.never)
        } else {
            // Keep a stable navigation stack and scroll position for each older-OS tab.
            TabView(selection: $selection) {
                ForEach(CordTab.allCases) { tab in
                    screen(tab)
                        .toolbar(.hidden, for: .tabBar)
                        .tag(tab)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LegacyTabs(selection: $selection, language: language)
            }
        }
    }
}

private struct LegacyTabs: View {
    @Binding var selection: CordTab
    let language: DisplayLanguage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @Namespace private var capsule
    private var solid: Bool { opaque || contrast == .increased }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(CordTab.allCases) { tab in
                let active = tab == selection
                Button {
                    guard selection != tab else { return }
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 21, weight: .semibold))
                            .scaleEffect(active && !reduceMotion ? 1.06 : 1)
                        Text(tab.title(language)).cordFont(.caption2, weight: .semibold)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .background {
                        if active {
                            Capsule().fill(Color.primary.opacity(scheme == .dark ? 0.10 : 0.075))
                                .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.6))
                                .matchedGeometryEffect(id: "active", in: capsule)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title(language))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.14), value: selection)
        .padding(5)
        .background {
            if solid { Capsule().fill(Ink.cell) }
            else { Capsule().fill(.regularMaterial) }
        }
        .overlay(Capsule().stroke(.white.opacity(0.23), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
