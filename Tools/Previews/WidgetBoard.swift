import SwiftUI
import UIKit

// The app target only receives this file in a temporary simulator build.
private struct WidgetBoard: View {
    let language: DisplayLanguage
    var channels = false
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
            if channels {
                ChannelBoard(l: language, date: date)
            } else { HStack(spacing: 26) {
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
        } }.frame(width: 1010, height: 506).clipped()
    }
}

private struct ChannelBoard: View {
    let l: DisplayLanguage
    let date: Date
    var body: some View {
        let feed = InboxFeed(posts: [
            InboxPost(id: "1", server: "Megabox", channel: "music", author: "Mio",
                      text: l("新しいプレイリストを作ったよ 🎧", "Made a new playlist 🎧"), attachment: false,
                      date: date.addingTimeInterval(-180), link: URL(string: "https://discord.com")!),
            InboxPost(id: "2", server: "Studio", channel: "games", author: "Sora",
                      text: l("今夜のマイクラ、21時からどう？", "Minecraft tonight at nine?"), attachment: false,
                      date: date.addingTimeInterval(-1200), link: URL(string: "https://discord.com")!),
            InboxPost(id: "3", server: "Megabox", channel: "general", author: "Ren",
                      text: l("週末の写真を共有しました。", "Photos from the weekend are up!"), attachment: true,
                      date: date.addingTimeInterval(-2100), link: URL(string: "https://discord.com")!)
        ], configured: true)
        HStack(spacing: 26) {
            InboxCard(feed: feed, fetched: date, l: l)
                .frame(width: 338, height: 338)
                .clipShape(RoundedRectangle(cornerRadius: 23))
            VStack(spacing: 22) {
                VoiceCard(server: voice, l: l, fetched: date, limit: 3)
                    .environment(\.widgetLook, WidgetLook(theme: .forest))
                    .frame(width: 338, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 23))
                ActivityCard(profile: .sample, l: l, date: date, fetched: date)
                    .environment(\.widgetLook, WidgetLook(theme: .blurple, banners: false))
                    .frame(width: 338, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 23))
            }
        }.shadow(color: .black.opacity(0.25), radius: 12, y: 7)
    }
    private var voice: Peek {
        var server = Peek.rosterDemo
        server.rows = server.voiceParticipants()
        return server
    }
}

@MainActor
func renderReadmeCover() async throws {
    try await renderBoard(channels: true)
    try await renderBoard(channels: false)
}

@MainActor
private func renderBoard(channels: Bool) async throws {
    // A live hosting controller also renders UIKit-backed timed progress bars.
    // ImageRenderer substitutes placeholders for these controls.
    let language: DisplayLanguage = UserDefaults.standard.string(forKey: "language") == "ja" ? .ja : .en
    let url = URL.documentsDirectory.appending(path: channels ? "channels.png" : "cover.png")
    let board = WidgetBoard(language: language, channels: channels).environment(\.colorScheme, .dark)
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
