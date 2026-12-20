import SwiftUI
import UIKit

// The app target only receives this file in a temporary simulator build.
private struct WidgetBoard: View {
    let language: DisplayLanguage
    let date = Date()
    let people = ActivityList.sample
    let profile = Profile.sample

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.45),
                                    Color(red: 0.26, green: 0.27, blue: 0.75)],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))
            Image("NightRidge").resizable()
                .frame(width: 1350, height: 375).offset(x: 114, y: 68)
            HStack(spacing: 26) {
                ActivityListCard(list: people, l: language, date: date, fetched: date)
                    .frame(width: 338, height: 338)
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                VStack(spacing: 22) {
                    HStack(spacing: 22) {
                        ActivityCard(profile: profile, l: language, date: date, fetched: date, compact: true)
                            .frame(width: 158, height: 158)
                            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                        Card(item: .sample, layout: .banner, l: language)
                            .frame(width: 158, height: 158)
                            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    }
                    Card(item: .rosterDemo, layout: .compactRoster, l: language)
                        .frame(width: 338, height: 158)
                        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                }
            }.shadow(color: .black.opacity(0.25), radius: 12, y: 7)
        }.frame(width: 1010, height: 506).clipped()
    }
}

@MainActor
func renderReadmeCover() async throws {
    // A live hosting controller also renders UIKit-backed timed progress bars.
    // ImageRenderer substitutes placeholders for these controls.
    let language: DisplayLanguage = UserDefaults.standard.string(forKey: "language") == "ja" ? .ja : .en
    let url = URL.documentsDirectory.appending(path: "cover.png")
    let board = WidgetBoard(language: language).environment(\.colorScheme, .dark)
    let host = UIHostingController(rootView: board)
    host.safeAreaRegions = []
    let size = CGSize(width: 1010, height: 506)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: size, format: format)

    for _ in 0..<60 {
        if let parent = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .compactMap({ $0.keyWindow?.rootViewController }).first {
            parent.addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            parent.view.addSubview(host.view)
            host.didMove(toParent: parent)
            defer {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(800))
            let png = renderer.pngData { context in
                if !host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) {
                    host.view.layer.render(in: context.cgContext)
                }
            }
            try png.write(to: url, options: .atomic)
            return
        }
        try await Task.sleep(for: .milliseconds(200))
    }
    throw CocoaError(.fileWriteUnknown)
}
