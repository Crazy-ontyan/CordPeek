import SwiftUI

struct Avatar: View {
    let index: Int
    let photo: CGImage?
    let demo: Bool
    let status: String
    let side: CGFloat
    var body: some View {
        Group {
            if demo {
                Image("Pal\(index % 5)").resizable().scaledToFit().clipShape(Circle())
            } else { Face(index: index, image: photo, size: side) }
        }.frame(width: side, height: side)
            .overlay(alignment: .bottomTrailing) {
                let glyph = ["online":"circle.fill", "idle":"moon.fill", "dnd":"minus.circle.fill"][status] ?? "circle"
                Image(systemName: glyph).font(.system(size: side * 0.27, weight: .bold))
                    .foregroundStyle(["online": Color.green,"idle": .yellow,"dnd": .red][status] ?? .gray)
                    .padding(2).background(Ink.cell, in: Circle())
            }.accessibilityHidden(true)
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

struct PageTitle: View {
    var title: String
    var icon = false
    var busy = false
    var editName: String? = nil
    var edit: () -> Void = {}
    var body: some View {
        HStack(spacing: 10) {
            if icon { Image("PeekMark").resizable().frame(width: 38, height: 38).accessibilityHidden(true) }
            Text(title).cordFont(.largeTitle, weight: .black).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if busy { ProgressView() }
            if let editName {
                Button(action: edit) {
                    Image(systemName: "plus").font(.title3.bold()).frame(width: 44, height: 44)
                        .background(Ink.cell, in: Circle())
                }.accessibilityLabel(editName)
            }
        }
    }
}

private struct ConnectCard: View {
    let l: DisplayLanguage
    let connect: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(l("Discordと連携", "Connect Discord"), systemImage: "person.2.wave.2.fill").cordFont(.headline)
            Text(l("BotのURLからお気に入りとサーバーを読み込めます。公開データを使う場合は右上の＋からIDを追加してください。",
                   "Import favorites and a server from your bot URL, or use + to add IDs for public data."))
                .cordFont(.subheadline).foregroundStyle(Ink.quiet)
            Button(action: connect) {
                Label(l("Botに接続", "Connect Bot"), systemImage: "link").frame(maxWidth: .infinity, minHeight: 36)
            }.buttonStyle(.borderedProminent).tint(Ink.fills[0])
        }.padding(16).background(Ink.cell, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct HomeScreen: View {
    @EnvironmentObject private var library: Library
    let l: DisplayLanguage
    let edit: () -> Void
    let connect: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(title: "CordPeek", icon: true, busy: library.loadingPeople, editName: Editor.friends.title(l), edit: edit)
                if library.people.profiles.isEmpty {
                    if !library.loadingPeople { ConnectCard(l: l, connect: connect) }
                } else {
                    HStack {
                        Text(l("お気に入り", "Favorites")).cordFont(.title3, weight: .bold)
                        Spacer()
                        if library.people.profiles.first?.demo == true { Text(l("見本", "Demo")).cordFont(.footnote).foregroundStyle(Ink.quiet) }
                        else if let updated = library.updated { Text(updated, style: .time).cordFont(.footnote).foregroundStyle(Ink.quiet) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(library.people.profiles.indices, id: \.self) { i in
                                let profile = library.people.profiles[i]
                                let p = profile.presence
                                VStack(spacing: 6) {
                                    Avatar(index: i, photo: profile.image, demo: profile.demo, status: p?.discord_status ?? "", side: 54)
                                    Text(p?.discord_user.global_name ?? p?.discord_user.username ?? "#\(i + 1)")
                                        .cordFont(.footnote, weight: .medium).lineLimit(1)
                                }.frame(width: 72).accessibilityElement(children: .combine)
                                    .accessibilityValue(statusText(p?.discord_status, l))
                            }
                        }
                    }
                    Text(l("アクティビティ", "Activity")).cordFont(.title3, weight: .bold)
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        VStack(spacing: 12) {
                            ForEach(library.people.profiles.indices, id: \.self) { index in
                                FriendActivity(profile: library.people.profiles[index], index: index, date: timeline.date, l: l)
                            }
                        }
                    }
                }
                Button(action: edit) {
                    Label(Editor.friends.title(l), systemImage: "person.2.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
    }
}

private struct FriendActivity: View {
    let profile: Profile
    let index: Int
    let date: Date
    let l: DisplayLanguage
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let p = profile.presence
        let game = p?.game(at: date)
        let track = p?.song(at: date)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Avatar(index: index, photo: profile.image, demo: profile.demo, status: p?.discord_status ?? "", side: 32)
                Text(p?.discord_user.global_name ?? p?.discord_user.username ?? l("ユーザー \(index + 1)", "User \(index + 1)")).cordFont(.headline)
                Spacer(minLength: 0)
                if p != nil { Text(statusText(p?.discord_status, l)).cordFont(.caption).foregroundStyle(Ink.quiet) }
            }
            if let game {
                HStack(spacing: 11) {
                    Artwork(image: profile.gameURL == game.artworkURL ? profile.gameImage : nil,
                            album: false, side: 46, demo: profile.demo, alternate: index == 2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(game.name).cordFont(.headline)
                        HStack(spacing: 5) {
                            Image(systemName: "gamecontroller.fill").foregroundStyle(.tint)
                            Text(game.details ?? game.state ?? l("プレイ中", "Playing"))
                        }.cordFont(.subheadline).foregroundStyle(Ink.quiet)
                        if size.isAccessibilitySize, let start = game.timestamps?.begin, start <= date {
                            Text(start, style: .timer).monospacedDigit()
                        }
                    }
                    Spacer(minLength: 0)
                    if !size.isAccessibilitySize, let start = game.timestamps?.begin, start <= date {
                        Text(start, style: .timer).cordFont(.footnote).monospacedDigit().multilineTextAlignment(.trailing)
                            .frame(width: 72).foregroundStyle(Ink.quiet)
                    }
                }
            }
            if let track {
                if game != nil { Divider() }
                HStack(spacing: 11) {
                    Artwork(image: profile.albumImage, album: true, side: 46, demo: profile.demo, alternate: index == 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.song).cordFont(.headline)
                        Label(track.artist, systemImage: "music.note").cordFont(.subheadline)
                            .foregroundStyle(Ink.quiet, Ink.accents[1])
                        if let start = track.timestamps.begin, let end = track.timestamps.finish, start < end {
                            ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() },
                                         currentValueLabel: { EmptyView() }).tint(Ink.accents[1]).frame(height: 5)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if game == nil && track == nil {
                Text(profile.problem == .unavailable ? l("取得先で未公開", "No public profile") :
                        profile.problem?.title(l) ?? l("公開中のアクティビティなし", "No shared activity"))
                    .cordFont(.subheadline).foregroundStyle(Ink.quiet)
            }
        }.padding(15).background(Ink.cell, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct ServerScreen: View {
    @EnvironmentObject private var library: Library
    let l: DisplayLanguage
    let edit: () -> Void
    let connect: () -> Void
    private var s: Peek { library.server }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(title: l("サーバー", "Servers"), busy: library.loadingServers, editName: Editor.servers.title(l), edit: edit)
                if library.servers.isEmpty {
                    if !library.loadingServers { ConnectCard(l: l, connect: connect) }
                } else {
                    if library.servers.count > 1 {
                        Picker(l("サーバー", "Servers"), selection: $library.current) {
                            ForEach(library.servers.indices, id: \.self) { i in Text(library.servers[i].name).tag(i) }
                        }.pickerStyle(.segmented)
                    }
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 102).overlay(Image("NightRidge").resizable().scaledToFill()).clipped().accessibilityHidden(true)
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.name).cordFont(.title2, weight: .bold)
                                Text(s.notice?.title(l) ?? l("\(s.online)人オンライン", "\(s.online) online"))
                                    .cordFont(.subheadline).foregroundStyle(Ink.quiet)
                            }
                            Spacer()
                            if s.demo { Text(l("見本", "Demo")).cordFont(.footnote).foregroundStyle(Ink.quiet) }
                            if let url = s.url { Link(destination: url) { Label("Discord", systemImage: "arrow.up.right") }.frame(minHeight: 44) }
                        }.padding(15)
                    }.background(Ink.cell).clipShape(RoundedRectangle(cornerRadius: 19))
                    if s.notice == nil {
                        Label(l("ボイスチャンネル", "Voice Channels"), systemImage: "speaker.wave.2.fill").cordFont(.headline)
                        VStack(spacing: 0) {
                            if s.channels.isEmpty { Text(l("表示できる通話はありません", "No visible channels")).padding() }
                            ForEach(Array(s.channels.prefix(8)), id: \.id) { channel in
                                let members = s.members.filter { $0.channel_id == channel.id }
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Ink.quiet)
                                        Text(channel.name).cordFont(.headline)
                                        Spacer()
                                        if !members.isEmpty { Text(l("\(members.count)人", "\(members.count)")).foregroundStyle(Ink.accents[1]) }
                                    }
                                    ForEach(Array(members.prefix(5).indices), id: \.self) { i in
                                        let m = members[i]
                                        let j = s.rows.firstIndex(where: { $0.username == m.username && $0.avatar_url == m.avatar_url })
                                        HStack {
                                            Avatar(index: j ?? i, photo: j.flatMap { s.faces[$0] }, demo: s.demo, status: m.status ?? "", side: 27)
                                            Text(m.username ?? "—").cordFont(.subheadline)
                                            Spacer()
                                            Image(systemName: "headphones").foregroundStyle(Ink.quiet).accessibilityHidden(true)
                                        }.padding(.leading, 25)
                                    }
                                }.padding(14)
                                if channel.id != s.channels.prefix(8).last?.id { Divider().padding(.leading, 14) }
                            }
                        }.frame(maxWidth: .infinity).background(Ink.cell, in: RoundedRectangle(cornerRadius: 18))
                        Text(l("メンバー", "Members")).cordFont(.headline)
                        VStack(spacing: 12) {
                            ForEach(s.rows.indices, id: \.self) { i in
                                let m = s.rows[i]
                                HStack {
                                    Avatar(index: i, photo: s.faces[i], demo: s.demo, status: m.status ?? "", side: 34)
                                    Text(m.username ?? "—").cordFont(.headline)
                                    Spacer()
                                    Text(m.game?.name ?? statusText(m.status, l)).cordFont(.footnote).foregroundStyle(Ink.quiet)
                                }
                            }
                            if s.rows.isEmpty { Text(l("該当者なし", "No matches")) }
                            if s.partial { Text(l("公開情報の一部を表示", "Partial list")).cordFont(.footnote) }
                        }.padding(14).frame(maxWidth: .infinity).background(Ink.cell, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
                Button(Editor.servers.title(l), action: edit).frame(maxWidth: .infinity, minHeight: 44)
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
    }
}
