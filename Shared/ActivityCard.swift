import SwiftUI

struct ProfileBanner: View {
    let image: CGImage

    var body: some View {
        Color.clear.overlay {
            Image(decorative: image, scale: 1).resizable().scaledToFill()
        }.clipped().accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct ActivityBackground: View {
    @Environment(\.widgetLook) private var look
    let profile: Profile
    var row = false

    var body: some View {
        let base = row ? look.theme.bodyColor : look.theme.header
        base.overlay {
            if look.banners, let banner = profile.banner {
                ProfileBanner(image: banner)
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.38), .black.opacity(row ? 0.78 : 0.65),
                                                .black.opacity(row ? 0.68 : 0.56)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
            }
        }.overlay { Nameplate(image: profile.image?.plate) }
    }
}

private struct PlaybackLine: View {
    let interval: ClosedRange<Date>
    var showTimes = true

    var body: some View {
        VStack(spacing: 4) {
            ProgressView(timerInterval: interval, countsDown: false,
                         label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.linear).tint(.mint).frame(height: 5)
            if showTimes {
                HStack(spacing: 4) {
                    Text(timerInterval: interval, countsDown: false,
                         showsHours: interval.upperBound.timeIntervalSince(interval.lowerBound) >= 3600)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: Presence.NowPlaying.length(interval)).fixedSize()
                }.font(.cord(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
    }
}

/// The full playback layout is reserved for one track. Mixed activities share the available rows.
private struct NowPlayingPanel: View {
    @Environment(\.widgetLook) private var look
    let profile: Profile
    let track: Presence.NowPlaying
    let date: Date
    let compact: Bool
    var expanded = false

    private var clock: ClosedRange<Date>? { look.timers ? track.playback(at: date) : nil }

    private var player: some View {
        HStack(spacing: 5) {
            Image(systemName: "waveform").font(.system(size: 12, weight: .semibold))
            Text(verbatim: track.player).font(.cord(size: 11, weight: .semibold)).lineLimit(1)
        }.foregroundStyle(.mint)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 3) {
            Text(verbatim: track.title)
                .font(.cord(size: compact ? 14 : 19, weight: .bold))
                .lineLimit(compact || clock == nil || track.artist == nil ? 2 : 1)
                .minimumScaleFactor(compact ? 0.9 : 0.82).truncationMode(.tail)
                .multilineTextAlignment(.leading)
            if let artist = track.artist {
                Text(verbatim: artist).font(.cord(size: compact ? 12 : 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78)).lineLimit(1).minimumScaleFactor(0.9)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func sleeve(_ side: CGFloat) -> some View {
        if look.artwork {
            Artwork(image: profile.artwork(for: track), album: true, side: side, demo: profile.demo)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: side * 0.12, style: .continuous)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        }
    }

    var body: some View {
        GeometryReader { bounds in
            let height = bounds.size.height
            if expanded {
                VStack(alignment: .leading, spacing: 7) {
                    sleeve(min(164, max(88, height - 137)))
                        .frame(maxWidth: .infinity)
                    player
                    details
                    if let clock { PlaybackLine(interval: clock) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if compact {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        sleeve(min(53, max(36, height - 55)))
                        details
                    }
                    if let clock {
                        PlaybackLine(interval: clock)
                    } else {
                        player
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                HStack(spacing: 13) {
                    sleeve(min(100, max(58, height - 23)))
                    VStack(alignment: .leading, spacing: 4) {
                        player
                        details
                        if let clock {
                            PlaybackLine(interval: clock).padding(.top, 4)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: .infinity)
            }
        }.contentShape(Rectangle())
    }
}

struct ActivityCard: View {
    @Environment(\.widgetLook) private var look
    let profile: Profile
    let l: DisplayLanguage
    let date: Date
    let fetched: Date
    var compact = false
    var expanded = false
    var reload: AnyView? = nil

    private var inset: CGFloat { compact ? 10 : 14 }
    private var titleFont: Font { .cord(size: compact ? 12 : 15, weight: .bold) }
    private var detailFont: Font { .cord(size: compact ? 10 : 12) }

    private func artwork(_ image: CGImage?, album: Bool) -> some View {
        Group { if look.artwork { Artwork(image: image, album: album, side: compact ? 32 : 38, demo: profile.demo) } }
    }

    private func timer(_ start: Date) -> some View {
        Text(start, style: .timer)
            .font(detailFont.monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
            .multilineTextAlignment(compact ? .leading : .trailing)
            .frame(width: compact ? 72 : 74, alignment: compact ? .leading : .trailing)
    }

    private func gameRow(_ game: Presence.Game) -> some View {
        HStack(spacing: compact ? 7 : 10) {
            artwork(profile.artwork(for: game), album: false)
            VStack(alignment: .leading, spacing: 1) {
                Text(game.name).font(titleFont)
                if look.timers, compact, let start = game.timestamps?.begin, start <= date {
                    timer(start)
                } else if let details = game.details ?? game.state {
                    Text(details).font(detailFont).opacity(0.72)
                }
            }
            Spacer(minLength: 0)
            if look.timers, !compact, let start = game.timestamps?.begin, start <= date {
                timer(start)
            }
        }
    }

    private func trackRow(_ track: Presence.NowPlaying) -> some View {
        HStack(spacing: compact ? 7 : 10) {
            artwork(profile.artwork(for: track), album: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: track.title).font(titleFont).truncationMode(.tail)
                if let artist = track.artist { Text(verbatim: artist).font(detailFont).opacity(0.78) }
                if look.timers, let clock = track.playback(at: date) {
                    PlaybackLine(interval: clock, showTimes: false)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !compact, look.timers, let clock = track.playback(at: date) {
                Text(verbatim: Presence.NowPlaying.length(clock))
                    .font(detailFont.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    @ViewBuilder private func trackBody(_ track: Presence.NowPlaying, solo: Bool) -> some View {
        if solo {
            NowPlayingPanel(profile: profile, track: track, date: date, compact: compact, expanded: expanded)
        } else {
            trackRow(track)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let p = profile.presence {
                let visible = p.display(at: date, limit: 2)
                let music = visible.soloTrack != nil
                HStack(spacing: compact ? 6 : 8) {
                    Face(index: 1, image: profile.image, size: compact ? 24 : 28)
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(["online": Color.green, "idle": .yellow, "dnd": .red][p.discord_status] ?? .gray)
                                .frame(width: 9, height: 9).overlay(Circle().stroke(look.theme.header, lineWidth: 2))
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.discord_user.global_name ?? p.discord_user.username).font(titleFont)
                            .lineLimit(1).truncationMode(.tail).minimumScaleFactor(1)
                        if music, compact, !profile.demo, reload != nil {
                            UpdateAge(fetched: fetched, l: l)
                        }
                    }
                    Spacer(minLength: 0)
                    if profile.demo { Text(l("見本", "Demo")).cordFont(.caption2) }
                    else if !compact || reload == nil { UpdateAge(fetched: fetched, l: l).frame(maxWidth: 76) }
                    if let reload { reload }
                }.padding(.horizontal, inset).padding(.vertical, 7)
                    .background(ActivityBackground(profile: profile))
                if compact, !music, !profile.demo, look.updated, reload != nil {
                    UpdateAge(fetched: fetched, l: l).padding(.horizontal, inset).padding(.top, 2)
                }
                VStack(alignment: .leading, spacing: compact ? 8 : 9) {
                    ForEach(visible.games.indices, id: \.self) { i in gameRow(visible.games[i]) }
                    ForEach(visible.tracks.indices, id: \.self) { i in
                        let track = visible.tracks[i]
                        if compact { trackBody(track, solo: music) }
                        else {
                            Link(destination: track.link(look.music)) { trackBody(track, solo: music) }
                                .buttonStyle(.plain)
                        }
                    }
                    ForEach(visible.other.indices, id: \.self) { i in
                        let other = visible.other[i]
                        Label(other.summary, systemImage: other.symbol)
                            .font(titleFont).lineLimit(visible.count == 1 ? 3 : 2)
                    }
                    if visible.count == 0 {
                        if let last = p.display(at: fetched, limit: 2).tracks.last {
                            HStack(spacing: compact ? 7 : 10) {
                                artwork(profile.artwork(for: last), album: true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l("前の曲", "Last played")).font(detailFont).opacity(0.75)
                                    Text(last.title).font(titleFont).truncationMode(.tail)
                                    if let artist = last.artist { Text(artist).font(detailFont).opacity(0.75) }
                                }
                            }
                        } else {
                            Text(l("公開中のアクティビティなし", "No shared activity")).cordFont(.caption).lineLimit(2)
                        }
                    }
                }.padding(.horizontal, inset).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                HStack {
                    Text(l("アクティビティ", "Activity")).cordFont(.body, weight: .bold)
                    if let reload { reload }
                }
                Text(profile.problem == .unavailable ? l("取得先で未公開", "No public profile") :
                        profile.problem == .invalid ? l("ユーザーIDを確認", "Check user ID") :
                        profile.problem?.title(l) ?? "").cordFont(.caption).lineLimit(2)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65).background(look.theme.bodyColor)
    }
}

struct Artwork: View {
    let image: CGImage?
    let album: Bool
    let side: CGFloat
    let demo: Bool
    var alternate = false

    var body: some View {
        return ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } else if demo {
                Image(album ? (alternate ? "DemoBlue" : "DemoCover") : (alternate ? "DemoBall" : "DemoGame")).resizable().scaledToFit()
            } else {
                Image(systemName: album ? "music.note" : "gamecontroller.fill")
                    .font(.system(size: side * 0.45, weight: .medium))
                    .foregroundStyle(album ? Color.mint : iris)
            }
        }
        .frame(width: side, height: side)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: album ? 4 : 8, style: .continuous))
        .accessibilityHidden(true)
    }

}

struct ActivityListCard: View {
    @Environment(\.widgetLook) private var look
    let list: ActivityList
    let l: DisplayLanguage
    let date: Date
    let fetched: Date
    var reload: AnyView? = nil

    var body: some View {
        if list.profiles.count == 1, let profile = list.profiles.first,
           profile.presence?.display(at: date, limit: 2).soloTrack != nil {
            ActivityCard(profile: profile, l: l, date: date, fetched: fetched, expanded: true, reload: reload)
        } else {
            roster
        }
    }

    private var roster: some View {
        VStack(spacing: 0) {
            HStack {
                Text(l("アクティビティ", "Activity")).font(.cord(size: 16, weight: .bold))
                Spacer()
                if list.profiles.first?.demo == true {
                    Text(l("見本", "Demo")).cordFont(.caption2)
                } else {
                    UpdateAge(fetched: fetched, l: l)
                }
                if let reload { reload }
            }.padding(.horizontal, 16).frame(height: 41).background(look.theme.header)
            let visible = list.onlineFirst
            ForEach(visible.indices, id: \.self) { i in
                if i > 0 { Color.white.opacity(0.09).frame(height: 1).padding(.leading, 62) }
                person(visible[i].element, index: visible[i].offset)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(ActivityBackground(profile: visible[i].element, row: true))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(.white).background(look.theme.bodyColor)
    }

    private func problem(_ notice: Notice?) -> String {
        switch notice {
        case .invalid: return l("ユーザーIDを確認", "Check user ID")
        case .unavailable: return l("取得先で未公開", "No public profile")
        default: return (notice ?? .failed).title(l)
        }
    }

    private func person(_ profile: Profile, index: Int) -> some View {
        let p = profile.presence
        let visible = p?.display(at: date, limit: 2) ?? Presence.Display()
        let status = p?.discord_status ?? ""
        let side: CGFloat = list.profiles.count > 3 ? 36 : 41
        let cover: CGFloat = list.profiles.count > 3 ? 48 : list.profiles.count == 3 ? 60 : 80
        return HStack(spacing: 11) {
            Face(index: index + 1, image: profile.image, size: side)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(["online": Color.green, "idle": .yellow, "dnd": .red][status] ?? .gray)
                        .frame(width: 10, height: 10).overlay(Circle().stroke(look.theme.bodyColor, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(p?.discord_user.global_name ?? p?.discord_user.username ??
                         l("ユーザー \(index + 1)", "User \(index + 1)"))
                        .font(.cord(size: 14, weight: .bold))
                        .lineLimit(1).truncationMode(.tail).minimumScaleFactor(1)
                    if visible.count > 0 {
                        Text(statusText(status, l)).font(.cord(size: 11))
                            .foregroundStyle(.white.opacity(0.72)).layoutPriority(1)
                    }
                }
                ForEach(visible.games.indices, id: \.self) { i in
                    let game = visible.games[i]
                    HStack(spacing: 5) {
                        Image(systemName: "gamecontroller.fill").foregroundStyle(iris).frame(width: 15)
                        Text(game.name)
                        if look.timers, let start = game.timestamps?.begin, start <= date {
                            Text(start, style: .timer).monospacedDigit().opacity(0.78)
                                .frame(width: 58, alignment: .leading)
                        }
                    }
                }
                ForEach(visible.tracks.indices, id: \.self) { i in
                    let song = visible.tracks[i]
                    Link(destination: song.link(look.music)) {
                        VStack(alignment: .leading, spacing: 2) {
                            if visible.count == 1 {
                                HStack(spacing: 4) {
                                    Image(systemName: "waveform").foregroundStyle(.mint)
                                    Text(verbatim: song.title).font(.cord(size: 13, weight: .semibold))
                                }
                                if let artist = song.artist {
                                    Text(verbatim: artist).font(.cord(size: 11)).foregroundStyle(.white.opacity(0.78))
                                }
                            } else {
                                HStack(spacing: 5) {
                                    Image(systemName: "music.note").foregroundStyle(.mint).frame(width: 15)
                                    Text(verbatim: song.summary).truncationMode(.tail)
                                }
                            }
                            if look.timers, visible.count == 1 || list.profiles.count < 4,
                               let clock = song.playback(at: date) {
                                PlaybackLine(interval: clock, showTimes: visible.count == 1 && list.profiles.count < 4)
                                    .padding(.top, 2)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                }
                ForEach(visible.other.indices, id: \.self) { i in
                    let other = visible.other[i]
                    Label(other.summary, systemImage: other.symbol)
                }
                if visible.count == 0 {
                    if p == nil {
                        Text(problem(profile.problem)).foregroundStyle(.secondary)
                    } else {
                        Text(statusText(status, l)).opacity(0.72)
                    }
                }
            }.font(.cord(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
            if look.artwork { HStack(spacing: 5) {
                ForEach(visible.games.indices, id: \.self) { i in
                    Artwork(image: profile.artwork(for: visible.games[i]),
                            album: false, side: visible.count == 1 ? side : 30, demo: profile.demo, alternate: index == 2)
                }
                ForEach(visible.tracks.indices, id: \.self) { i in
                    Artwork(image: profile.artwork(for: visible.tracks[i]), album: true, side: visible.count == 1 ? cover : 30,
                            demo: profile.demo, alternate: index == 1)
                }
            } }
        }.accessibilityElement(children: .combine)
    }
}
