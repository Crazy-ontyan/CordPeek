import SwiftUI

struct Avatar: View {
    let index: Int
    let photo: AvatarImages?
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
            Label(l("接続先を選択", "Choose a source"), systemImage: "person.2.wave.2.fill").cordFont(.headline)
            Text(l("サーバーはURLから登録できます。Lanyardで公開している人を追加するには右上の＋をタップしてください。",
                   "Register a server by URL or use + on Home for Lanyard IDs."))
                .cordFont(.subheadline).foregroundStyle(Ink.quiet)
            Button(action: connect) {
                Label(l("サーバーを追加", "Add Server"), systemImage: "link").frame(maxWidth: .infinity, minHeight: 36)
            }.buttonStyle(.borderedProminent).tint(Ink.fills[0])
        }.padding(16).background(Ink.cell, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct HomeScreen: View {
    @EnvironmentObject private var library: Library
    let l: DisplayLanguage
    let edit: () -> Void
    let connect: () -> Void
    let usesBot: Bool
    @Binding var favorites: [String]
    @Binding var book: ServerBook

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(title: "CordPeek", icon: true, busy: library.loadingPeople, editName: Editor.friends.title(l), edit: edit)
                if !book.servers.filter(\.bot).isEmpty || !book.legacyAPI.isEmpty {
                    HStack {
                        Text(l("取得先", "Source")).foregroundStyle(Ink.quiet)
                        Spacer()
                        SourcePicker(l: l, book: $book).labelsHidden()
                    }
                }
                if library.people.profiles.isEmpty {
                    if usesBot {
                        if favorites.isEmpty {
                            Text(l("サーバーで名前の横の☆をタップして、見たい人を選んでください。",
                                   "Choose people by tapping the star next to their name in Servers."))
                                .cordFont(.subheadline).foregroundStyle(Ink.quiet)
                        }
                    } else if !library.loadingPeople { ConnectCard(l: l, connect: connect) }
                } else {
                    HStack {
                        Text(l("お気に入り", "Favorites")).cordFont(.title3, weight: .bold)
                        Spacer()
                        if library.people.profiles.first?.demo == true { Text(l("見本", "Demo")).cordFont(.footnote).foregroundStyle(Ink.quiet) }
                        else if let updated = library.updated { Text(updated, style: .time).cordFont(.footnote).foregroundStyle(Ink.quiet) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(library.people.onlineFirst, id: \.offset) { i, profile in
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
                        LazyVStack(spacing: 12) {
                            ForEach(library.people.onlineFirst, id: \.offset) { index, profile in
                                FriendActivity(profile: profile, index: index, date: timeline.date, l: l,
                                               favoriteID: usesBot ? profile.requestedID : nil,
                                               favorites: $favorites)
                            }
                        }
                    }
                }
                Button(action: edit) {
                    Label(usesBot ? l("サーバーから選ぶ", "Choose from Server") : Editor.friends.title(l), systemImage: "person.2.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
    }
}

private struct FriendActivity: View {
    @AppStorage("songService") private var service = MusicService.automatic
    let profile: Profile
    let index: Int
    let date: Date
    let l: DisplayLanguage
    let favoriteID: String?
    @Binding var favorites: [String]
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let p = profile.presence
        let visible = p?.display(at: date) ?? Presence.Display()
        let extra = visible.other
        VStack(alignment: .leading, spacing: 10) {
            if let banner = profile.banner {
                ProfileBanner(image: banner)
                    .aspectRatio(3.2, contentMode: .fit)
                    .padding(.horizontal, -15).padding(.top, -15)
            }
            HStack(spacing: 10) {
                Avatar(index: index, photo: profile.image, demo: profile.demo,
                       status: p?.discord_status ?? "", side: profile.banner == nil ? 32 : 54)
                    .background(Ink.cell, in: Circle().inset(by: -3))
                    .offset(y: profile.banner == nil ? 0 : -18)
                    .frame(height: profile.banner == nil ? 32 : 42)
                Text(p?.discord_user.global_name ?? p?.discord_user.username ?? l("ユーザー \(index + 1)", "User \(index + 1)")).cordFont(.headline)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if let p {
                    Text(statusText(p.discord_status, l)).cordFont(.caption).foregroundStyle(Ink.quiet)
                        .layoutPriority(1)
                }
                if let favoriteID {
                    FavoriteStar(id: favoriteID, name: p?.discord_user.global_name ?? p?.discord_user.username ?? favoriteID,
                                 l: l, favorites: $favorites)
                }
            }.background { Nameplate(image: profile.image?.plate, opacity: 0.32).clipShape(RoundedRectangle(cornerRadius: 9)) }
            ForEach(visible.games.indices, id: \.self) { i in
                let game = visible.games[i]
                if i > 0 { Divider() }
                HStack(spacing: 11) {
                    Artwork(image: profile.artwork(for: game),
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
            ForEach(visible.tracks.indices, id: \.self) { i in
                let track = visible.tracks[i]
                if !visible.games.isEmpty || i > 0 { Divider() }
                Link(destination: track.link(service)) { HStack(spacing: 11) {
                    Artwork(image: profile.artwork(for: track), album: true, side: 46, demo: profile.demo, alternate: index == 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title).cordFont(.headline)
                        if let artist = track.artist {
                            Label(artist, systemImage: "music.note").cordFont(.subheadline)
                                .foregroundStyle(Ink.quiet, Ink.accents[1])
                        }
                        if let start = track.timestamps.begin, let end = track.timestamps.finish, start < end {
                            ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() },
                                         currentValueLabel: { EmptyView() }).tint(Ink.accents[1]).frame(height: 5)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                } }.buttonStyle(.plain)
            }
            ForEach(extra.indices, id: \.self) { i in
                let activity = extra[i]
                Label(activity.summary, systemImage: activity.symbol)
                    .cordFont(.subheadline).foregroundStyle(Ink.quiet, Ink.accents[0])
            }
            if visible.count == 0 {
                Text(profile.problem == .unavailable ? l("取得先で未公開", "No public profile") :
                        profile.problem?.title(l) ?? l("公開中のアクティビティなし", "No shared activity"))
                    .cordFont(.subheadline).foregroundStyle(Ink.quiet)
            }
        }.padding(15).background(Ink.cell).clipShape(RoundedRectangle(cornerRadius: 19))
    }
}

struct ServerScreen: View {
    @EnvironmentObject private var library: Library
    let l: DisplayLanguage
    let edit: () -> Void
    let connect: () -> Void
    let usesBot: Bool
    @Binding var favorites: [String]
    let showHome: () -> Void
    @Binding var book: ServerBook
    let inbox: () -> Void
    private var s: Peek { library.server }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(title: l("サーバー", "Servers"), busy: library.loadingServers, editName: Editor.servers.title(l), edit: edit)
                if !book.servers.isEmpty {
                    HStack {
                        Picker(l("サーバー", "Server"), selection: $book.selected) {
                            ForEach(book.servers) { record in Text(record.name).tag(record.id) }
                        }.labelsHidden().pickerStyle(.menu)
                        Spacer()
                        Button(action: inbox) { Label(l("受信箱", "Inbox"), systemImage: "tray.fill") }
                    }
                }
                if library.servers.isEmpty {
                    if book.servers.isEmpty && !library.loadingServers {
                        Button(action: connect) { Label(Editor.add.title(l), systemImage: "link") }
                        Text(l("サーバーURLを登録して、メンバーや通話を確認できます。",
                               "Add a server URL to view members and voice channels.")).foregroundStyle(Ink.quiet)
                    }
                } else {
                    VStack(spacing: 0) {
                        ServerBanner(server: s, fallback: Ink.pair(0xe0e2ee, 0x303239)).frame(height: 120)
                        HStack(spacing: 10) {
                            ServerIcon(server: s, size: 46)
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
                            ForEach(s.channels, id: \.id) { channel in
                                let members = s.members.filter { $0.channel_id == channel.id }
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: channel.locked == true ? "lock.fill" : "speaker.wave.2.fill").foregroundStyle(Ink.quiet)
                                        Text(channel.name).cordFont(.headline)
                                        Spacer()
                                        if !members.isEmpty { Text(l("\(members.count)人", "\(members.count)")).foregroundStyle(Ink.accents[1]) }
                                    }
                                    ForEach(members.indices, id: \.self) { i in
                                        let m = members[i]
                                        HStack {
                                            MemberAvatar(member: m, index: i, demo: s.demo, side: 27)
                                            Text(m.username ?? "—").cordFont(.subheadline).lineLimit(1).truncationMode(.tail)
                                            Spacer()
                                            Image(systemName: "headphones").foregroundStyle(Ink.quiet).accessibilityHidden(true)
                                        }.padding(.leading, 25)
                                    }
                                }.padding(14)
                                if channel.id != s.channels.last?.id { Divider().padding(.leading, 14) }
                            }
                        }.frame(maxWidth: .infinity).background(Ink.cell, in: RoundedRectangle(cornerRadius: 18))
                        MemberList(server: s, l: l, usesBot: usesBot && library.current == 0,
                                   favorites: $favorites, showHome: showHome).id(library.current)
                    }
                }
                Button(Editor.servers.title(l), action: edit).frame(maxWidth: .infinity, minHeight: 44)
            }.padding(18)
        }.background(Ink.canvas).toolbar(.hidden, for: .navigationBar)
    }
}
