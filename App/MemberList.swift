import SwiftUI

struct MemberAvatar: View {
    let member: Guild.Member
    let index: Int
    let demo: Bool
    let side: CGFloat
    @State private var image: CGImage?

    var body: some View {
        Avatar(index: index, photo: image, demo: demo, status: member.status ?? "", side: side)
            .task(id: member.avatar_url) {
                image = nil
                guard !demo else { return }
                let result = await Peek.avatar(member.avatar_url)
                if !Task.isCancelled { image = result }
            }
    }
}

struct MemberList: View {
    let server: Peek
    let l: DisplayLanguage
    @State private var query = ""
    @State private var botsExpanded = false

    var body: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = server.members.filter {
            filter.isEmpty || ($0.username ?? "").localizedCaseInsensitiveContains(filter)
        }
        let people = matches.filter { $0.bot != true }
        let bots = matches.filter { $0.bot == true }
        LazyVStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(l("メンバー", "Members")).cordFont(.headline)
                Text(String(people.count)).cordFont(.subheadline).foregroundStyle(Ink.quiet)
                Spacer()
                if server.partial { Text(l("一部のみ", "Partial list")).cordFont(.caption) }
            }
            if !server.demo {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Ink.quiet)
                    TextField(l("名前で検索", "Search members"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel(l("クリア", "Clear"))
                    }
                }.padding(12).background(Ink.cell, in: RoundedRectangle(cornerRadius: 14))
            }
            if matches.isEmpty { Text(l("該当者なし", "No matches")).foregroundStyle(Ink.quiet) }
            rows(people)
            if !bots.isEmpty {
                Button { botsExpanded.toggle() } label: {
                    HStack {
                        Text(l("Bot", "Bots")).cordFont(.headline)
                        Text(String(bots.count)).foregroundStyle(Ink.quiet)
                        Spacer()
                        Image(systemName: botsExpanded || !filter.isEmpty ? "chevron.up" : "chevron.down")
                    }.frame(minHeight: 44)
                }.disabled(!filter.isEmpty)
                if botsExpanded || !filter.isEmpty { rows(bots) }
            }
        }
    }

    private func rows(_ members: [Guild.Member]) -> some View {
        ForEach(members.indices, id: \.self) { i in
            let member = members[i]
            HStack(spacing: 12) {
                MemberAvatar(member: member, index: i, demo: server.demo, side: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(member.username ?? "—").cordFont(.headline).lineLimit(1)
                    if let game = member.game?.name {
                        Label(game, systemImage: "gamecontroller.fill")
                            .cordFont(.footnote).foregroundStyle(Ink.quiet).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if member.channel_id != nil { Image(systemName: "headphones").foregroundStyle(.tint) }
                Text(statusText(member.status, l)).cordFont(.caption).foregroundStyle(Ink.quiet)
            }.padding(12).background(Ink.cell, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .combine)
        }
    }
}
