import SwiftUI

struct MemberAvatar: View {
    let member: Guild.Member
    let index: Int
    let demo: Bool
    let side: CGFloat
    @State private var image: AvatarImages?

    var body: some View {
        Avatar(index: index, photo: image, demo: demo, status: member.status ?? "", side: side)
            .task(id: member.avatarSource) {
                image = nil
                guard !demo else { return }
                let result = await member.avatarSource.load()
                if !Task.isCancelled { image = result }
            }
    }
}

struct FavoriteStar: View {
    let id: String
    let name: String
    let l: DisplayLanguage
    @Binding var favorites: [String]
    private var selected: Bool { favorites.contains(id) }

    var body: some View {
        Button {
            favorites = ActivityList.toggling(id, in: favorites)
        } label: {
            Image(systemName: selected ? "star.fill" : "star")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(selected ? Ink.pair(0xa56600, 0xffcf53) : Ink.quiet)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(selected ? l("\(name)をお気に入りから外す", "Remove \(name) from favorites")
                                         : l("\(name)をお気に入りに追加", "Add \(name) to favorites"))
    }
}

private struct MemberPlate: View {
    let source: AvatarSource
    @State private var image: CGImage?
    var body: some View {
        Nameplate(image: image, opacity: 0.32)
            .task(id: source.plateURL) {
                image = nil
                let value = await Peek.thumbnail(source.plateURL, maxPixels: 480)
                if !Task.isCancelled { image = value }
            }
    }
}

struct MemberList: View {
    let server: Peek
    let l: DisplayLanguage
    let usesBot: Bool
    @Binding var favorites: [String]
    let showHome: () -> Void
    private var canFavorite: Bool { usesBot && server.supportsFavorites && !server.demo }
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
            if canFavorite {
                Button(action: showHome) {
                    HStack(spacing: 8) {
                        Label(l("お気に入り", "Favorites"), systemImage: "star.fill")
                        Text(String(favorites.count)).monospacedDigit()
                        Spacer()
                        Text(l("ホームを見る", "View Home")).cordFont(.footnote)
                        Image(systemName: "chevron.right").font(.caption)
                    }.frame(minHeight: 44)
                }.disabled(favorites.isEmpty)
                if favorites.isEmpty {
                    Text(l("名前の横の☆をタップすると、ホームでアクティビティを確認できます。",
                           "Tap the star beside a name to see their activity on Home."))
                        .cordFont(.footnote).foregroundStyle(Ink.quiet)
                }
            } else if usesBot && !server.demo {
                Text(l("メンバーから選ぶにはCordPeek Botを更新してください。",
                       "Update CordPeek Bot to choose favorites from this list."))
                    .cordFont(.footnote).foregroundStyle(Ink.quiet)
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
                    Text(member.username ?? "—").cordFont(.headline).lineLimit(1).truncationMode(.tail)
                    if let game = member.game?.name {
                        Label(game, systemImage: "gamecontroller.fill")
                            .cordFont(.footnote).foregroundStyle(Ink.quiet).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if member.channel_id != nil { Image(systemName: "headphones").foregroundStyle(.tint) }
                Text(statusText(member.status, l)).cordFont(.caption).foregroundStyle(Ink.quiet)
                    .layoutPriority(1)
                if canFavorite, member.bot == false, let id = member.id, Profile.validID(id) {
                    FavoriteStar(id: id, name: member.username ?? id, l: l, favorites: $favorites)
                }
            }.padding(12).background { MemberPlate(source: member.avatarSource) }
                .background(Ink.cell).clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .contain)
        }
    }
}
