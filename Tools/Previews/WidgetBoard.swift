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
    var feed: InboxFeed {
        InboxFeed(posts: [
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
    }
    var body: some View {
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

private struct InboxBoard: View {
    let l: DisplayLanguage
    let vertical: Bool
    let date = Date()

    private func card(_ count: Int) -> some View {
        let feed = ChannelBoard(l: l, date: date).feed
        let reload = AnyView(Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
            .frame(width: 29, height: 29).background(.white.opacity(0.12), in: Circle()))
        return InboxCard(feed: feed, fetched: date.addingTimeInterval(-120), l: l, limit: count, reload: reload)
            .frame(width: count == 1 ? 158 : 338, height: count == 3 ? 338 : 158)
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .shadow(color: .black.opacity(0.24), radius: 10, y: 6)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.45),
                                    Color(red: 0.26, green: 0.27, blue: 0.75)],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))
            Image("NightRidge").resizable().scaledToFill()
                .frame(width: vertical ? 390 : 1350, height: vertical ? 794 : 375)
                .clipped().offset(x: vertical ? 0 : 114, y: vertical ? 0 : 68)
            if vertical {
                VStack(spacing: 22) {
                    card(1)
                    card(2)
                    card(3)
                }
            } else {
                HStack(spacing: 28) {
                    card(1)
                    card(2)
                    card(3)
                }
            }
        }.frame(width: vertical ? 390 : 1010, height: vertical ? 794 : 506).clipped()
    }
}

// Exercise the real music views with local artwork and no server credentials.
private struct MusicBoard: View {
    let l: DisplayLanguage
    let date = Date()
    var expanded = false

    private var reload: AnyView {
        AnyView(Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
            .frame(width: 29, height: 29).background(.white.opacity(0.12), in: Circle()))
    }

    private var song: Profile {
        let ms = date.timeIntervalSince1970 * 1000
        let art = URL(string: "https://i.scdn.co/image/sample")!
        let cover = UIGraphicsImageRenderer(size: CGSize(width: 164, height: 164)).image { _ in
            UIImage(named: "DemoCover")?.draw(in: CGRect(x: 0, y: 0, width: 164, height: 164))
        }
        var profile = Profile(presence: Presence(
            discord_user: .init(id: "", username: "sora", global_name: "Sora", avatar: nil),
            discord_status: "online", activities: [],
            spotify: .init(song: "Night Walk", artist: "Aoi", timestamps: .init(start: ms - 86000, end: ms + 124000),
                           album_art_url: art.absoluteString),
            listening_to_spotify: true))
        profile.artworkImages[art] = cover.cgImage
        return profile
    }

    private func card(_ profile: Profile, compact: Bool = false) -> some View {
        ActivityCard(profile: profile, l: l, date: date, fetched: date.addingTimeInterval(-84),
                     compact: compact, reload: reload)
            .frame(width: compact ? 158 : 338, height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private func profiles(for music: Profile) -> [Profile] {
        if expanded { return [music] }
        var group = ActivityList.sample.profiles
        if let p = group[0].presence {
            group[0].presence = Presence(discord_user: .init(id: "", username: "haru", global_name: "Haru", avatar: nil),
                                         discord_status: "dnd", activities: p.activities,
                                         spotify: p.spotify, listening_to_spotify: p.listening_to_spotify)
        }
        return [music, group[1], group[0], group[2]]
    }

    var body: some View {
        let music = song
        let profiles = profiles(for: music)
        ZStack {
            LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.45),
                                    Color(red: 0.26, green: 0.27, blue: 0.75)],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))
            Image("NightRidge").resizable().frame(width: 1350, height: 375).offset(x: 114, y: 68)
            HStack(spacing: 22) {
                if expanded {
                    VStack(spacing: 22) {
                        card(music)
                        card(.sample)
                    }
                } else {
                    card(music, compact: true)
                    card(music)
                }
                ActivityListCard(list: ActivityList(profiles: profiles), l: l, date: date,
                                 fetched: date.addingTimeInterval(-84), reload: reload)
                    .frame(width: 338, height: 338)
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            }.shadow(color: .black.opacity(0.25), radius: 12, y: 7)
        }.frame(width: 1010, height: 506).clipped()
    }
}

@MainActor
func renderReadmeCover() async throws {
    let language: DisplayLanguage = UserDefaults.standard.string(forKey: "language") == "ja" ? .ja : .en
    try await renderBoard(MusicBoard(l: language), file: "music.png")
    try await renderBoard(MusicBoard(l: language, expanded: true), file: "music-expanded.png")
    try await renderBoard(InboxBoard(l: language, vertical: false), file: "inbox.png")
    try await renderBoard(InboxBoard(l: language, vertical: true), file: "inbox-vertical.png",
                          size: CGSize(width: 390, height: 794))
    try await renderBoard(WidgetBoard(language: language, channels: true), file: "channels.png")
    try await renderBoard(WidgetBoard(language: language), file: "cover.png")
}

@MainActor
private func renderBoard<Content: View>(_ view: Content, file: String,
                                        size: CGSize = CGSize(width: 1010, height: 506)) async throws {
    // A live hosting controller also renders UIKit-backed timed progress bars.
    // ImageRenderer substitutes placeholders for these controls.
    let url = URL.documentsDirectory.appending(path: file)
    let board = view.environment(\.colorScheme, .dark)
    let host = UIHostingController(rootView: board)
    host.safeAreaRegions = []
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
