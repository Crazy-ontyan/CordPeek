import SwiftUI

struct VoiceCard: View {
    let server: Peek
    let l: DisplayLanguage
    let fetched: Date
    let limit: Int
    var reload: AnyView? = nil
    @Environment(\.widgetLook) private var look

    var body: some View {
        let members = server.rows
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "waveform").foregroundStyle(.mint)
                Text(server.name).font(.cord(size: 14, weight: .bold)).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(members.count)").monospacedDigit()
                if limit > 2 { UpdateAge(fetched: fetched, l: l) }
                if let reload { reload }
            }.padding(.horizontal, 10).frame(height: 39)
                .background { ServerBanner(server: server, fallback: look.theme.header, dimming: 0.65) }
            if members.isEmpty {
                Text(server.notice?.title(l) ?? l("通話中の人はいません", "No one in voice"))
                    .cordFont(.caption).multilineTextAlignment(.center).padding(8).frame(maxHeight: .infinity)
            } else {
                ForEach(members.indices.prefix(limit), id: \.self) { index in
                    let member = members[index]
                    let channel = server.channels.first { $0.id == member.channel_id }
                    let label = HStack(spacing: 7) {
                        Face(index: index, image: server.faces[index], size: 25)
                        if member.starred(in: server.favorites) {
                            Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(member.username ?? "—").font(.cord(size: 13, weight: .semibold))
                            if limit == 2 {
                                HStack(spacing: 2) {
                                    if channel?.locked == true { Image(systemName: "lock.fill") }
                                    Text(channel?.name ?? "")
                                }.font(.cord(size: 10)).opacity(0.75)
                            }
                        }
                        Spacer(minLength: 0)
                        if limit > 2 { Label(channel?.name ?? "", systemImage: channel?.locked == true ? "lock.fill" : "speaker.wave.2.fill").font(.cord(size: 11)).opacity(0.8) }
                    }.lineLimit(1).padding(.horizontal, 11).frame(maxHeight: 46)
                        .background { Nameplate(image: server.faces[index]?.plate) }
                    if limit > 2, let base = server.url, let channel, Profile.validID(channel.id),
                       let id = base.pathComponents.dropFirst(2).first, Profile.validID(id),
                       let url = URL(string: "https://discord.com/channels/\(id)/\(channel.id)") {
                        Link(destination: url) { label }
                    } else { label }
                }
                if members.count < limit { Spacer(minLength: 0) }
            }
            if limit == 2 { UpdateAge(fetched: fetched, l: l).padding(.bottom, 4) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white).background(look.theme.bodyColor)
            .privacySensitive(server.channels.contains { $0.locked == true })
    }
}
