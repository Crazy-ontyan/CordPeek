import SwiftUI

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
                    Card(item: .sample, layout: .voice, l: language)
                        .frame(width: 338, height: 158)
                        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                }
            }.shadow(color: .black.opacity(0.25), radius: 12, y: 7)
        }.frame(width: 1010, height: 506).clipped()
    }
}

@MainActor
func renderReadmeCover() throws {
    let language: DisplayLanguage = UserDefaults.standard.string(forKey: "language") == "ja" ? .ja : .en
    let board = WidgetBoard(language: language).environment(\.colorScheme, .dark)
    let renderer = ImageRenderer(content: board)
    renderer.scale = 2
    guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: URL.documentsDirectory.appending(path: "cover.png"), options: .atomic)
}
