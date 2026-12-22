import SwiftUI

let surface = Color(red: 0.18, green: 0.19, blue: 0.21)
let panel = Color(red: 0.12, green: 0.13, blue: 0.15)
let iris = Color(red: 0.48, green: 0.54, blue: 0.89)

struct Face: View {
    let index: Int
    var image: AvatarImages? = nil
    var size: CGFloat = 28
    var body: some View {
        // Reserve the outer rim for decoration without moving the status badge.
        let decoration = image?.base == nil ? nil : image?.decoration
        let diameter = decoration == nil ? size : size / 1.2
        Group {
            if let base = image?.base {
                Image(decorative: base, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill").resizable().scaledToFit().padding(size * 0.21)
                    .foregroundStyle(.white).background([Color.pink, iris, .purple, .orange, .mint][index % 5])
            }
        }.frame(width: diameter, height: diameter).clipShape(Circle())
            .overlay {
                if let decoration {
                    Image(decorative: decoration, scale: 1).resizable().scaledToFit()
                        .frame(width: size, height: size)
                } else {
                    Circle().stroke(surface, lineWidth: 1.5)
                }
            }
            .frame(width: size, height: size)
    }
}

struct ServerIcon: View {
    let server: Peek
    let size: CGFloat

    var body: some View {
        Group {
            if let icon = server.icon {
                Image(decorative: icon, scale: 1).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.indigo
                    Text(String(server.name.prefix(1)).uppercased())
                        .font(.cord(size: size * 0.56, weight: .black)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.35, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct ServerBanner: View {
    @Environment(\.widgetLook) private var look
    let server: Peek
    var fallback: Color = panel
    var dimming: Double = 0

    var body: some View {
        fallback.overlay {
            if look.banners, let image = server.banner {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .overlay(.black.opacity(dimming))
            }
        }.clipped().accessibilityHidden(true)
    }
}

struct Card: View {
    @Environment(\.widgetLook) private var look
    let item: Peek
    var second: Peek = .second
    let layout: PeekLayout
    let l: DisplayLanguage
    var reload: AnyView? = nil
    var date: Date = .now
    var fetched: Date? = nil

    func summary(_ server: Peek) -> some View {
        HStack(spacing: 5) {
            ServerIcon(server: server, size: 39)
            VStack(spacing: 4) {
                if let notice = server.notice {
                    Text(server.name).cordFont(.caption, weight: .bold)
                    Text(notice.title(l)).cordFont(.caption2)
                } else {
                    HStack(spacing: -10) {
                        ForEach(0..<min(3, max(server.online, 0), server.demo ? 3 : server.summaryMembers.count), id: \.self) { n in
                            Face(index: n, image: server.summaryFaces[n], size: 25).zIndex(Double(3 - n))
                        }
                    }
                    Text(l("\(server.online)人オンライン", "\(server.online) online"))
                        .font(.cord(size: 11)).foregroundStyle(.white.opacity(0.78))
                }
            }.frame(maxWidth: .infinity)
        }.padding(.horizontal, 9).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(look.theme.bodyColor, in: RoundedRectangle(cornerRadius: 17))
            .accessibilityLabel("\(server.name) \(server.online)")
    }

    var banner: some View {
        ZStack {
            ServerBanner(server: item, fallback: look.theme.header, dimming: 0.38)
            Text(item.name).cordFont(.headline, weight: .bold).shadow(radius: 4).padding(.horizontal, 8)
        }.frame(maxHeight: .infinity)
    }

    private func roster(compact: Bool) -> some View {
        let limit = compact ? 3 : 5
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                ServerIcon(server: item, size: compact ? 23 : 29)
                Text(item.name).font(.cord(size: compact ? 15 : 17, weight: .bold))
                Spacer(minLength: 0)
                if item.demo { Text(l("見本", "Demo")).cordFont(.caption2) }
                if item.notice == nil {
                    Text(l("\(item.online)人オンライン", "\(item.online) online"))
                        .foregroundStyle(.mint).font(.cord(size: compact ? 11 : 12, weight: .semibold))
                        .layoutPriority(1)
                }
                if let fetched, !item.demo { UpdateAge(fetched: fetched, l: l).frame(maxWidth: 59) }
                if let reload { reload }
            }.padding(.horizontal, 13).frame(height: compact ? 38 : 50)
                .background { ServerBanner(server: item, fallback: look.theme.header, dimming: 0.62) }
            if item.rows.isEmpty {
                Text(item.notice?.title(l) ?? l("該当者なし", "No matches"))
                    .cordFont(.subheadline).frame(maxHeight: .infinity)
            }
            ForEach(item.rows.indices.prefix(limit), id: \.self) { index in
                let member = item.rows[index]
                HStack(spacing: compact ? 6 : 8) {
                    Face(index: index, image: item.faces[index], size: compact ? 25 : 34)
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(["idle": Color.yellow, "dnd": .red, "online": .green][member.status ?? ""] ?? .gray)
                                .frame(width: compact ? 10 : 12, height: compact ? 10 : 12)
                                .overlay(Circle().stroke(look.theme.bodyColor, lineWidth: 2))
                        }
                    Text(member.username ?? "—").font(.cord(size: compact ? 13 : 15, weight: .semibold))
                        .lineLimit(1).truncationMode(.tail).minimumScaleFactor(1)
                        .frame(minWidth: 38, alignment: .leading)
                    if member.starred(in: item.favorites) {
                        Image(systemName: "star.fill").font(.system(size: compact ? 10 : 12))
                            .foregroundStyle(.yellow).accessibilityLabel(l("お気に入り", "Favorite"))
                    }
                    Spacer(minLength: 1)
                    if member.channel_id != nil { Image(systemName: "headphones").font(.caption2) }
                    if look.activity, let activity = item.rowActivity(index, at: date) {
                        HStack(spacing: 4) {
                            if activity.kind == .music {
                                Image(systemName: "music.note").accessibilityLabel(l("音楽", "Music"))
                            }
                            Text(verbatim: activity.text).lineLimit(1)
                                .minimumScaleFactor(1).truncationMode(.tail)
                        }
                        .font(.cord(size: compact ? 11 : 13))
                        .foregroundStyle(activity.kind == .music ? Color.mint : Color(red: 0.69, green: 0.72, blue: 1))
                        .frame(maxWidth: compact ? 136 : 145, alignment: .trailing)
                        .layoutPriority(1)
                    } else {
                        Text(statusText(member.status, l)).font(.cord(size: compact ? 11 : 13))
                            .foregroundStyle(Color.white.opacity(0.72)).minimumScaleFactor(1).layoutPriority(1)
                    }
                }.padding(.horizontal, 14).frame(maxHeight: compact ? 44 : 56)
                    .background { Nameplate(image: item.faces[index]?.plate) }
                    .accessibilityElement(children: .combine)
            }
            if item.rows.count < limit && !item.rows.isEmpty { Spacer(minLength: 0) }
            if !compact && (item.partial || item.rows.count > limit) {
                Text(item.partial ? l("一部のみ", "Partial list") : l("ほか\(item.rows.count - limit)件", "\(item.rows.count - limit) more"))
                    .cordFont(.caption2).foregroundStyle(.secondary).padding(.bottom, 5)
            }
        }.background(look.theme.bodyColor)
    }

    var inbox: some View {
        VStack(spacing: 0) {
            HStack {
                Text(l("受信箱", "Inbox")).cordFont(.headline)
                Text(l("見本", "Demo")).cordFont(.caption2).foregroundStyle(iris)
                Spacer()
                Text(l("すべて消去", "Clear All")).cordFont(.caption).padding(8).background(look.theme.bodyColor, in: Capsule())
            }.padding(12).background(look.theme.header)
            ForEach(0..<2, id: \.self) { n in
                VStack(spacing: 8) {
                    HStack {
                        ServerIcon(server: n == 0 ? .sample : .second, size: 30)
                        VStack(alignment: .leading) {
                            Text(n == 0 ? "# Game Chat 1" : "# 👋 general").cordFont(.subheadline, weight: .bold)
                            Text(n == 0 ? "Megabox" : "Studio").cordFont(.caption2).opacity(0.65)
                        }
                        Spacer()
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.gray)
                    }.padding(.horizontal, 7)
                    HStack {
                        Face(index: n + 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n == 0 ? "Sora   12:45" : "Alex   12:43").foregroundStyle(iris)
                            Text(n == 0 ? l("@Mio 今夜遊べる？", "@Mio Game tonight?") : l("ようこそ、@Ren 👋", "Welcome @Ren 👋"))
                        }.cordFont(.caption)
                        Spacer()
                    }.padding(9).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
                }.padding(.horizontal, 10).frame(maxHeight: .infinity)
            }
            Text(l("ほかに未読5件", "5 more unread")).cordFont(.caption).padding(7)
                .background(look.theme.header, in: Capsule()).padding(.bottom, 10)
        }.background(look.theme.bodyColor)
    }

    var body: some View {
        Group {
            switch layout {
            case .banner: VStack(spacing: 0) { banner; summary(item) }.background(look.theme.header)
            case .pair: VStack(spacing: 3) { summary(item); summary(second) }.padding(3).background(look.theme.header)
            case .compactRoster: roster(compact: true)
            case .roster: roster(compact: false)
            case .inbox: inbox
            }
        }.foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.62)
            .overlay(alignment: .topLeading) {
                if layout.small, let fetched, look.updated, !item.demo {
                    UpdateAge(fetched: fetched, l: l).padding(3).background(look.theme.header.opacity(0.9), in: Capsule())
                        .frame(maxWidth: 74, alignment: .leading).padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if layout.small, let reload { reload.padding(3) }
                else if layout.small && (item.demo || (layout == .pair && second.demo)) {
                    Text(l("見本", "Demo")).font(.cord(size: 9)).foregroundStyle(.white)
                        .padding(3).background(look.theme.header, in: Capsule()).padding(3)
                }
            }
    }
}
