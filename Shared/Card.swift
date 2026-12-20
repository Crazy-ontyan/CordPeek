import SwiftUI

let surface = Color(red: 0.18, green: 0.19, blue: 0.21)
let panel = Color(red: 0.12, green: 0.13, blue: 0.15)
let iris = Color(red: 0.48, green: 0.54, blue: 0.89)

struct Face: View {
    let index: Int
    var image: CGImage? = nil
    var size: CGFloat = 28
    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill").resizable().scaledToFit().padding(size * 0.21)
                    .foregroundStyle(.white).background([Color.pink, iris, .purple, .orange, .mint][index % 5])
            }
        }.frame(width: size, height: size).clipShape(Circle())
            .overlay(Circle().stroke(surface, lineWidth: 1.5))
    }
}

struct Card: View {
    let item: Peek
    var second: Peek = .second
    let layout: PeekLayout
    let l: DisplayLanguage
    var reload: AnyView? = nil

    func logo(_ server: Peek, size: CGFloat = 43) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.35).fill(server.name == "Studio" ? Color.indigo : Color.purple)
            Text(String(server.name.prefix(1)).uppercased())
                .font(.cord(size: size * 0.6, weight: .black)).foregroundStyle(.yellow)
        }.frame(width: size, height: size)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 9))
                    .padding(4).background(surface, in: Circle()).offset(x: 3, y: 2)
            }
    }

    func summary(_ server: Peek) -> some View {
        HStack(spacing: 5) {
            logo(server, size: 39)
            VStack(spacing: 4) {
                if let notice = server.notice {
                    Text(server.name).cordFont(.caption, weight: .bold)
                    Text(notice.title(l)).cordFont(.caption2)
                } else {
                    HStack(spacing: -10) {
                        ForEach(0..<min(3, max(server.online, 0), server.demo ? 3 : server.members.count), id: \.self) { n in
                            Face(index: n, image: server.faces[n], size: 25).zIndex(Double(3 - n))
                        }
                    }
                    Text(l("\(server.online)人オンライン", "\(server.online) online"))
                        .font(.cord(size: 11)).foregroundStyle(.white.opacity(0.78))
                }
            }.frame(maxWidth: .infinity)
        }.padding(.horizontal, 9).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(surface, in: RoundedRectangle(cornerRadius: 17))
            .accessibilityLabel("\(server.name) \(server.online)")
    }

    var banner: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .purple, panel], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack {
                Image(systemName: "sparkles").font(.title3)
                Spacer()
                Image(systemName: "cube.fill").font(.system(size: 42)).rotationEffect(.degrees(14))
                    .foregroundStyle(.yellow, .purple)
            }.padding(.horizontal, 12).opacity(0.55)
            Text(item.name).cordFont(.headline, weight: .bold).shadow(radius: 4).padding(.horizontal, 8)
        }.frame(maxHeight: .infinity)
    }

    var voice: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                logo(item)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).cordFont(.headline)
                    Text(item.room.map { "# " + $0 } ?? item.notice?.title(l) ?? l("通話情報なし", "No visible call"))
                        .cordFont(.caption).foregroundStyle(.white.opacity(0.65))
                }
                Spacer(minLength: 1)
                if let reload { reload }
                Text(item.room == nil ? l("開く", "Open") : l("通話を開く", "Open Voice"))
                    .font(.cord(size: 12, weight: .semibold)).padding(.horizontal, 11)
                    .padding(.vertical, 8).background(iris, in: Capsule())
            }.padding(.horizontal, 13).frame(maxHeight: .infinity).background(panel)
            HStack(spacing: 7) {
                ForEach(0..<min(item.voice, 5), id: \.self) { n in
                    Face(index: n, image: item.faces[n], size: 32)
                }
                if item.voice > 5 { Text("+\(item.voice - 5)") }
                if item.voice == 0 { Text(item.notice?.title(l) ?? l("表示できる参加者なし", "No visible participants")) }
                Spacer(minLength: 0)
                if item.demo { Text(l("見本", "Demo")) }
                else if item.partial { Text(l("一部のみ", "Partial")) }
            }.cordFont(.caption).padding(.horizontal, 14).frame(maxHeight: .infinity)
        }.background(surface)
    }

    var roster: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(item.name).cordFont(.body, weight: .bold)
                Spacer()
                if item.demo { Text(l("見本", "Demo")).cordFont(.caption2) }
                if item.notice == nil { Text(l("\(item.online)人オンライン", "\(item.online) online")).foregroundStyle(.mint).cordFont(.caption) }
                if let reload { reload }
            }.padding(14).background(panel)
            if item.rows.isEmpty {
                Text(item.notice?.title(l) ?? l("該当者なし", "No matches")).padding()
                Spacer()
            }
            ForEach(item.rows.indices.prefix(5), id: \.self) { index in
                let member = item.rows[index]
                HStack(spacing: 10) {
                    Face(index: index, image: item.faces[index], size: 33)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.username ?? "—").cordFont(.subheadline, weight: .bold)
                        if let title = member.game?.name {
                            Label(title, systemImage: "gamecontroller.fill").cordFont(.caption).foregroundStyle(iris)
                        }
                    }
                    Spacer()
                    if member.channel_id != nil { Image(systemName: "headphones").font(.caption) }
                    Circle().fill(["idle": Color.yellow, "dnd": .red, "online": .green][member.status ?? ""] ?? .gray)
                        .frame(width: 9, height: 9)
                }.padding(.horizontal, 14).frame(maxHeight: 56)
            }
            Spacer(minLength: 0)
            if item.partial || item.rows.count > 5 { Text(item.partial ? l("一部のみ", "Partial list") : l("ほか\(item.rows.count - 5)件", "\(item.rows.count - 5) more")).cordFont(.caption2).padding(.horizontal).padding(.bottom, 6) }
        }.background(surface)
    }

    var inbox: some View {
        VStack(spacing: 0) {
            HStack {
                Text(l("受信箱", "Inbox")).cordFont(.headline)
                Text(l("見本", "Demo")).cordFont(.caption2).foregroundStyle(iris)
                Spacer()
                Text(l("すべて消去", "Clear All")).cordFont(.caption).padding(8).background(surface, in: Capsule())
            }.padding(12).background(panel)
            ForEach(0..<2, id: \.self) { n in
                VStack(spacing: 8) {
                    HStack {
                        logo(n == 0 ? .sample : .second, size: 30)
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
                .background(panel, in: Capsule()).padding(.bottom, 10)
        }.background(surface)
    }

    var body: some View {
        Group {
            switch layout {
            case .banner: VStack(spacing: 0) { banner; summary(item) }.background(panel)
            case .pair: VStack(spacing: 3) { summary(item); summary(second) }.padding(3).background(panel)
            case .voice: voice
            case .roster: roster
            case .inbox: inbox
            }
        }.foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.62)
            .overlay(alignment: .topTrailing) {
                if layout.small, let reload { reload.padding(3) }
                else if layout.small && (item.demo || (layout == .pair && second.demo)) {
                    Text(l("見本", "Demo")).font(.cord(size: 9)).foregroundStyle(.white)
                        .padding(3).background(panel, in: Capsule()).padding(3)
                }
            }
    }
}
