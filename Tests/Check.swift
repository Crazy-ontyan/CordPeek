import Foundation
import ImageIO

@main
struct Check {
    static func main() async throws {
        let id = "123456789012345678"
        precondition(Profile.endpoint("")?.host == "api.lanyard.rest")
        precondition(Profile.endpoint("http://example.com") == nil)
        precondition(Profile.endpoint("https://example.com?token=x") == nil)
        precondition(Profile.endpoint("https://example.com/users")?.appendingPathComponent(id).lastPathComponent == id)
        let link = "https://discord.com/channels/\(id)/\(id)"
        let dest = Destination(link + "/" + id + "?test=true")!
        precondition(dest.url.absoluteString == link && dest.server == id)
        precondition(Destination(id)?.server == id)
        precondition(Destination("https://example.org/channels/\(id)/\(id)") == nil)
        precondition(Destination("https://discord.com/channels/@me/\(id)")?.server == "@me")
        let json = """
        {"name":"Test","presence_count":120,"channels":[{"name":"VC","id":"1"}],
         "members":[{"channel_id":"1"},{},{"channel_id":"2"}]}
        """
        let guild = try JSONDecoder().decode(Guild.self, from: Data(json.utf8))
        let item = Peek.make(guild, title: "", url: dest.url)
        precondition(item.partial && item.channels.first?.name == "VC" && item.url == dest.url)
        precondition(LiveWidgetKind.allCases.map(\.rawValue) == ["PeekActivity", "DiscordPeek", "PeekVoice", "PeekInbox"])
        try checkWidgetSharing()
        try checkSourcesAndInbox()
        try await checkInboxInteractions()
        try checkAvatars()
        try checkProfileBanners()
        let filter = ActivityFilter(" MINECRAFT, Spotify\nvisual studio code ")
        precondition(filter.hides("Visual Studio Code") && !filter.hides("Visual Studio"))
        let sample = Profile.sample.presence!
        let playbackDate = Date(timeIntervalSince1970: 1000)
        func testPlayback(_ start: Double?, _ end: Double?) -> Presence.NowPlaying {
            Presence.NowPlaying(title: "Blue Hour", artist: "Nagi", timestamps: .init(start: start, end: end),
                                coverURL: nil, player: "Apple Music")!
        }
        let song = testPlayback(924000, 1090000)
        precondition(Presence.NowPlaying.length(song.playback(at: playbackDate)!) == "2:46")
        precondition(Presence.NowPlaying.length(testPlayback(100000, 3823000).playback(at: playbackDate)!) == "1:02:03")
        precondition(testPlayback(nil, 1090000).playback(at: playbackDate) == nil)
        precondition(testPlayback(1000001, 1100000).playback(at: playbackDate) == nil)
        precondition(testPlayback(900000, 1000000).playback(at: playbackDate) == nil)
        precondition(Presence.Display(tracks: [song]).soloTrack == song)
        precondition(Presence.Display(tracks: [song, song]).soloTrack == nil)
        precondition(sample.display(at: .now, limit: 2).soloTrack == nil)
        precondition(sample.excluding(filter).display(at: .now).count == 0)
        let music = sample.excluding(ActivityFilter("minecraft")).display(at: .now, limit: 1).tracks.first!
        precondition(music.link(.apple).host == "music.apple.com")
        precondition(music.link(.youtube).host == "music.youtube.com")
        let direct = Presence.NowPlaying(title: "A & B", artist: "あ", timestamps: nil, coverURL: nil,
                                        trackID: "1234567890123456789012")!
        precondition(direct.link().path == "/track/1234567890123456789012")
        precondition(Peek.rosterDemo.voiceParticipants().count == 3)
        precondition(Peek.rosterDemo.voiceParticipants(in: "2").isEmpty)
        var hidden = Peek.rosterDemo
        hidden.channels = []
        precondition(hidden.voiceParticipants().isEmpty)
        await checkVoicePicker()
        try await checkCloud()
        checkRotation()
        var icons = guild
        precondition(icons.iconURL(for: id) == nil)
        icons.icon_url = "https://cdn.discordapp.com/icons/\(id)/a_hash.png?size=128"
        precondition(icons.iconURL(for: id)?.lastPathComponent == "a_hash.png")
        precondition(icons.iconURL(for: id + "1") == nil)
        icons.icon_url = "https://example.org/icons/\(id)/hash.png"
        precondition(icons.iconURL(for: id) == nil)
        precondition(icons.bannerURL(for: id) == nil)
        icons.banner_url = "https://cdn.discordapp.com/banners/\(id)/a_hash.png?size=1024"
        precondition(icons.bannerURL(for: id)?.lastPathComponent == "a_hash.png")
        precondition(icons.bannerURL(for: id + "1") == nil)
        icons.banner_url = "https://cdn.discordapp.com/icons/\(id)/hash.png"
        precondition(icons.bannerURL(for: id) == nil)
        icons.banner_url = "https://example.org/banners/\(id)/hash.png"
        precondition(icons.bannerURL(for: id) == nil)
        precondition(statusText("dnd", .ja) == "取り込み中")
        precondition(statusText("idle", .en) == "Idle")
        checkMusicReload()
        checkRosterPriority()
        try checkRosterMusic()
        let members = (0..<105).map { i in
            Guild.Member(channel_id: nil, avatar_url: nil, username: "Account \(i)",
                         status: i == 0 ? "online" : "offline", game: nil, id: String(i), bot: i >= 100)
        }
        let full = Guild(name: "Guild", partial: false, presence_count: 1, channels: [], members: members)
        let roster = full.roster(matching: "")
        precondition(roster.count == 105 && roster.first?.status == "online")
        precondition(roster.last?.bot == true && roster[99].bot == false)
        precondition(full.roster(matching: "account 104").count == 1)
        precondition(!Peek.make(full, title: "", url: dest.url).partial)
        let extended = """
        {"discord_user":{"id":"123456789012345678","username":"User"},"discord_status":"online",
         "activities":[{"type":4,"name":"Shared status"},{"type":3,"name":"Video","details":"Episode"},
                       {"type":1,"name":"Ended","timestamps":{"end":1000}}],
         "spotify":{"song":"Track","artist":"Artist","timestamps":{}},"listening_to_spotify":true}
        """
        let live = try JSONDecoder().decode(Presence.self, from: Data(extended.utf8))
        precondition(live.display(at: .now).other.map(\.summary) == ["Video · Episode", "Shared status"])
        precondition(live.song(at: .now)?.song == "Track")
        let profile = Profile.sample.presence!
        precondition(profile.display(at: .now).games.first?.name == "Minecraft")
        precondition(profile.song(at: .now)?.artist == "Aoi")
        precondition(profile.song(at: Date().addingTimeInterval(181)) == nil)
        let gameNow = profile.display(at: .now).games[0]
        let status = live.activities[0]
        let otherMusic = Presence.Game(type: 2, name: "Player", details: "Track", state: nil, timestamps: nil)
        func rows(_ items: [Presence.Game], music: Bool = false, limit: Int = 2) -> Presence.Display {
            Presence(discord_user: profile.discord_user, discord_status: "online", activities: items,
                     spotify: music ? profile.spotify : nil, listening_to_spotify: music)
                .display(at: .now, limit: limit)
        }
        let both = rows([status, gameNow], music: true)
        precondition(both.count == 2 && both.games.count == 1 && both.tracks.count == 1 && both.other.isEmpty)
        precondition(rows([status, gameNow]).other.first?.type == 4)
        precondition(rows([status], music: true).count == 2)
        let listening = rows([status, otherMusic])
        precondition(listening.tracks.first?.summary == "Track" && listening.other.map(\.type) == [4])
        precondition(rows([otherMusic, gameNow, status]).tracks.count == 1)
        precondition(rows([otherMusic, gameNow, status]).other.isEmpty)
        precondition(rows([otherMusic], limit: 0).count == 0)
        let duplicate = Presence.Game(type: 2, name: "Spotify", details: "Night Walk", state: "Aoi", timestamps: nil)
        let mixedTracks = rows([otherMusic, duplicate], music: true)
        precondition(mixedTracks.tracks.map(\.title) == ["Night Walk", "Track"] && mixedTracks.other.isEmpty)
        precondition(rows([duplicate], music: true).count == 1)
        precondition(rows([status, gameNow, gameNow], music: true).games.count == 2)
        precondition(rows([status, gameNow, gameNow], music: true, limit: .max).count == 4)
        precondition(rows([live.activities[2], status, gameNow]).count == 2)
        precondition(profile.display(at: Date().addingTimeInterval(181), limit: 2).count == 1)
        let empty = await ActivityList.load("", large: true)
        precondition(empty.profiles.isEmpty)
        let unconfigured = await Peek.load("", label: "", shortcut: false)
        precondition(!unconfigured.demo && unconfigured.notice == .setup)
        let base = BotConfig.base("https://example.org/")!
        precondition(base.absoluteString == "https://example.org/v1")
        for invalid in ["", "http://example.org", "https://example.org/?key=abc", "https://example.org/token"] {
            precondition(BotConfig.base(invalid) == nil)
        }
        let source = base.appendingPathComponent("users").absoluteString
        let revision = "abcdef123456abcdef123456"
        precondition(LiveRefresh.url(source, after: revision)?.absoluteString == "https://example.org/v1/changes/users?after=\(revision)")
        precondition(LiveRefresh.url(source, after: "not a revision") == nil)
        precondition(LiveRefresh.url("", after: revision) == nil)
        precondition(ActivityList(profiles: [Profile(revision: revision), Profile(revision: revision)]).revision == revision)
        precondition(ActivityList(profiles: [Profile(revision: revision), Profile()]).revision == nil)
        let inputPair = WidgetInput(WidgetInput.copy(id, source: source), fallback: "https://wrong.example.org")
        precondition(inputPair.source == source && inputPair.target == id)
        precondition(Profile.endpoint(WidgetInput("|" + id).source) == nil)
        precondition(WidgetInput(id).source.isEmpty)
        precondition(BotConfig(guild_id: id, user_ids: [id], name: "").valid)
        precondition(!BotConfig(guild_id: id, user_ids: [id, id], name: "").valid)
        let clean = BotConfig(guild_id: id, user_ids: [], name: "Fresh install")
        let guildSource = base.appendingPathComponent("guilds").absoluteString
        precondition(clean.valid)
        precondition(clean.reconnecting(base, serverSource: guildSource, source: source, first: link))
        precondition(!clean.reconnecting(base, serverSource: guildSource, source: source, first: id + "9"))
        precondition(!BotConfig.linked(serverSource: guildSource, source: ""))
        precondition(!BotConfig.linked(serverSource: guildSource, source: "https://other.example/v1/users"))
        let rosterJSON = """
        {"name":"Guild","presence_count":1,"channels":[],"member_favorites":true,
         "members":[{"id":"123456789012345678","bot":false,"username":"Test"}]}
        """
        let privateRoster = try JSONDecoder().decode(Guild.self, from: Data(rosterJSON.utf8))
        precondition(privateRoster.member_favorites == true && privateRoster.members.first?.id == id)
        let selected = (0..<9).map { String(123456789012345670 + $0) }
        let starred = selected.reduce([String]()) { ActivityList.toggling($1, in: $0) }
        precondition(starred == selected)
        precondition(ActivityList.toggling(id, in: [id]).isEmpty)
        precondition(ActivityList.toggling("bad", in: starred) == selected)
        precondition(ActivityList.page(starred, index: 1) == Array(selected[4...7]))
        precondition(ActivityList.page(starred, index: 2) == [selected.last!])
        precondition(ActivityList.page(starred, index: 3).isEmpty)
        let all = await ActivityList.loadFavorites(starred) { uid in
            if uid == id { return Profile(problem: .missing) }
            return Profile(revision: uid)
        }
        precondition(all.profiles.compactMap(\.requestedID) == starred)
        precondition(all.profiles.count == 9 && all.profiles.last?.problem == .missing)
        precondition(all.profiles.compactMap(\.revision) == Array(selected.dropLast()))
        let demo = ActivityList.sample
        precondition(demo.profiles.count == 4 && demo.profiles.allSatisfy { $0.demo })
        let mixed = ActivityList(profiles: [demo.profiles[3], demo.profiles[2], demo.profiles[1]])
        precondition(mixed.onlineFirst.map(\.offset) == [1, 2, 0])
        let changes = demo.changes(after: .now)
        precondition(changes.count == 2 && changes[0] < changes[1])
        precondition(demo.changes(after: changes[0]) == [changes[1]])
        precondition(demo.changes(after: changes[1]).isEmpty)
        let input = "A, B\nA、C，D E"
        precondition(ActivityList.ids(input) == ["A", "B", "C", "D", "E"])
        let group = await ActivityList.load(input, large: true) { id in
            if id == "A" { try? await Task.sleep(nanoseconds: 10_000_000) }
            if id == "B" { return Profile(problem: .unavailable) }
            return Profile(presence: Presence(
                discord_user: .init(id: id, username: id, global_name: nil, avatar: nil),
                discord_status: "online", activities: [], spotify: nil, listening_to_spotify: false))
        }
        precondition(group.profiles.map { $0.presence?.discord_user.id } == ["A", nil, "C", "D"])
        precondition(group.profiles[1].problem == .unavailable)
        let single = await ActivityList.load(input, large: false) { _ in .sample }
        precondition(single.profiles.count == 1)
        let activity = """
        {"type":0,"name":"Demo","application_id":"123456789012345678",
         "assets":{"large_image":"351371005538729000","small_image":"351371005538729111"}}
        """
        var game = try JSONDecoder().decode(Presence.Game.self, from: Data(activity.utf8))
        precondition(game.artworkURL?.absoluteString == "https://cdn.discordapp.com/app-assets/123456789012345678/351371005538729000.png?size=128")
        game.assets = .init(large_image: nil, small_image: "42")
        precondition(game.artworkURL?.lastPathComponent == "42.png")
        game.assets = .init(large_image: "mp:external/abc/https/example.org/play.jpg", small_image: nil)
        precondition(game.artworkURL?.absoluteString == "https://media.discordapp.net/external/abc/https/example.org/play.jpg")
        game.assets = .init(large_image: "https://example.org/file.png", small_image: nil)
        precondition(game.artworkURL == nil)
        game.assets = .init(large_image: "spotify:abc123", small_image: nil)
        precondition(game.artworkURL?.absoluteString == "https://i.scdn.co/image/abc123")
        game.assets = nil
        precondition(game.artworkURL == nil)
        let spotify = """
        {"artist":"Aoi","song":"Night Walk","timestamps":{"start":1000,"end":2000},
         "album_art_url":"https://i.scdn.co/image/abc123"}
        """
        var track = try JSONDecoder().decode(Presence.Track.self, from: Data(spotify.utf8))
        precondition(track.coverURL?.absoluteString == "https://i.scdn.co/image/abc123")
        for raw in ["https://i.scdn.co.invalid/image/x", "http://i.scdn.co/image/x", "https://i.scdn.co@other.com/image/x"] {
            track.album_art_url = raw
            precondition(track.coverURL == nil)
        }
        precondition(Peek.decodeThumbnail(Data("no image".utf8)) == nil)
        let pixel = Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==")!
        precondition(Peek.decodeThumbnail(pixel)?.width == 1)
        precondition(DisplayLanguage.ja("日本語", "English") == "日本語")
        precondition(DisplayLanguage.en("日本語", "English") == "English")
        let voiceSettings = WidgetSettings(favorites: [], source: "", first: link, second: "",
                                           serverSource: "", label: "Voice", filter: "", shortcut: true, language: "en")
        let voiceLink = await voiceSettings.voice(room: id, limit: 3)
        precondition(voiceLink.notice == .shortcut && voiceLink.url == dest.url && voiceLink.rows.isEmpty)
        let shortcut = await Peek.load(link, label: "test", shortcut: true)
        precondition(shortcut.url == dest.url && shortcut.name == "test" && shortcut.notice == .shortcut)
    }

    static func checkVoicePicker() async {
        let server = "123456789012345678"
        let room = "223456789012345679"
        let base = "https://example.org/v1/guilds"
        let settings = WidgetSettings(favorites: [], source: "", first: server, second: "",
                                      serverSource: base, label: "Voice", filter: "", shortcut: false, language: "ja")
        let data = Data("""
        {"channels":[{"id":"1","name":"談話室"},{"id":"\(room)","name":"談話室","locked":true},
                     {"id":"1","name":"Repeated"},{"id":"all","name":"Invalid"}]}
        """.utf8)
        let channels = await settings.voiceChannels { request in
            precondition(request.url?.absoluteString == base + "/" + server)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        precondition(channels.map(\.id) == ["1", room] && channels.last?.locked == true)
        let denied = await settings.voiceChannels { request in
            (data, HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!)
        }
        precondition(denied.isEmpty)
        let pin = VoiceSelection.identifier(server: server, room: room)
        precondition(VoiceSelection.room(selection: pin, legacy: "1", server: server) == room)
        precondition(VoiceSelection.room(selection: nil, legacy: "1", server: server) == "1")
        precondition(VoiceSelection.room(selection: VoiceSelection.all, legacy: "1", server: server) == "")
        let changed = await settings.voice(room: "1", selection: VoiceSelection.identifier(server: "other", room: "1"), limit: 2)
        precondition(changed.notice == .voiceUnavailable && changed.rows.isEmpty)
        var empty = Peek.rosterDemo
        empty.channels = channels
        empty.selectVoiceRoom(room, serverID: server)
        precondition(empty.name == "談話室" && empty.notice == nil && empty.rows.isEmpty)
        precondition(empty.url?.lastPathComponent == room)
        var renamed = Peek.rosterDemo
        renamed.channels = [.init(id: "1", name: "Renamed")]
        renamed.selectVoiceRoom("1", serverID: server)
        precondition(renamed.name == "Renamed" && renamed.rows.count == 3)
        var revoked = Peek.rosterDemo
        revoked.selectVoiceRoom(room, serverID: server)
        precondition(revoked.notice == .voiceUnavailable && revoked.rows.isEmpty)
    }

    static func checkAvatars() throws {
        let fields = """
        {"id":"123456789012345678","username":"test","avatar":"global",
         "avatar_url":"https://cdn.discordapp.com/guilds/1/users/2/avatars/local.png?size=128",
         "avatar_decoration_data":{"asset":"a_456","sku_id":"123"}}
        """
        let decoder = JSONDecoder()
        let member = try decoder.decode(Guild.Member.self, from: Data(fields.utf8))
        let user = try decoder.decode(Presence.User.self, from: Data(fields.utf8))
        precondition(member.avatarSource == user.avatarSource)
        precondition(user.avatarSource.url?.contains("/avatars/local.png") == true)
        precondition(user.avatarSource.decoration?.url?.absoluteString ==
                     "https://cdn.discordapp.com/avatar-decoration-presets/a_456.png?size=128&passthrough=false")
        let legacy = #"{"id":"123456789012345678","username":"test","avatar":"global"}"#
        let plain = try decoder.decode(Presence.User.self, from: Data(legacy.utf8))
        precondition(plain.avatarSource.url == "https://cdn.discordapp.com/avatars/123456789012345678/global.png?size=128")
        precondition(plain.avatarSource.decoration == nil)
        var plate = plain.avatarSource
        plate.nameplate = "nameplates/nameplates/twilight/"
        precondition(plate.plateURL?.absoluteString == "https://cdn.discordapp.com/assets/collectibles/nameplates/nameplates/twilight/static.png")
        plate.nameplate = "nameplates/../"
        precondition(plate.plateURL == nil)
        let removed = try decoder.decode(Guild.Member.self, from: Data(#"{"avatar_decoration_data":null}"#.utf8))
        precondition(removed.avatarSource.decoration == nil)
        for asset in ["", "../other", "a_test?bad", "https://example.org", String(repeating: "a", count: 129)] {
            precondition(AvatarDecoration(asset: asset).url == nil)
        }
    }

    static func checkProfileBanners() throws {
        let id = "123456789012345678"
        let guild = "234567890123456789"
        let decoder = JSONDecoder()
        let json = """
        {"id":"\(id)", "username":"example", "banner":"a_hash", "banner_guild_id":null}
        """
        var user = try decoder.decode(Presence.User.self, from: Data(json.utf8))
        precondition(user.bannerURL?.absoluteString == "https://cdn.discordapp.com/banners/\(id)/a_hash.png?size=1024")
        user.banner_guild_id = guild
        precondition(user.bannerURL?.absoluteString ==
                     "https://cdn.discordapp.com/guilds/\(guild)/users/\(id)/banners/a_hash.png?size=1024")
        user.banner_guild_id = "../bad"
        precondition(user.bannerURL == nil)
        user.banner_guild_id = nil
        for invalid in ["", "/avatars", "..", "a?size=1", "a#b", String(repeating: "x", count: 129)] {
            user.banner = invalid
            precondition(user.bannerURL == nil)
        }
        for fields in ["", #","banner":null,"banner_guild_id":null"#] {
            let plain = try decoder.decode(Presence.User.self,
                from: Data("{\"id\":\"\(id)\",\"username\":\"plain\"\(fields)}".utf8))
            precondition(plain.bannerURL == nil)
        }
    }

    static func checkRosterPriority() {
        func member(_ id: String, _ status: String, bot: Bool = false) -> Guild.Member {
            Guild.Member(channel_id: nil, avatar_url: nil, username: id, status: status,
                         game: nil, id: id, bot: bot)
        }
        let guild = Guild(name: "Test", partial: false, presence_count: 3, channels: [],
                          members: [member("A", "offline"), member("B", "online"),
                                    member("C", "offline"), member("D", "idle"),
                                    member("E", "dnd"), member("Bot", "online", bot: true)])
        let ordered = guild.roster(matching: "", favorites: ["C", "D", "Bot"])
        precondition(ordered.compactMap(\.id) == ["D", "B", "E", "C", "A", "Bot"])
        precondition(guild.roster(matching: "c", favorites: ["C"]).first?.id == "C")
        let banner = Peek(name: guild.name, members: ordered)
        precondition(banner.summaryMembers.compactMap(\.id) == ["D", "B", "E"])
        precondition(!ordered.last!.starred(in: ["Bot"]))
    }

    static func checkCloud() async throws {
        let base = BotConfig.base("https://device.example.ts.net")!
        let key = String(repeating: "a", count: 64)
        let route = CloudRoute(origin: "https://bot.example.workers.dev", key: key)
        let original = URLRequest(url: base.appendingPathComponent("guilds/123456789012345678"))
        let directory = route.request(URLRequest(url: base.appendingPathComponent("servers")))!
        precondition(directory.value(forHTTPHeaderField: "X-CordPeek-Member") == nil)
        let extra = JoinedServer(id: "234567890123456789", name: "Second", primary: false)
        let scoped = extra.base(base)
        let api = scoped.appendingPathComponent("guilds").absoluteString
        let users = scoped.appendingPathComponent("users").absoluteString
        precondition(CloudRoute.storageAccount(scoped) != CloudRoute.storageAccount(base))
        precondition(CloudRoute.storageAccount(scoped.appendingPathComponent("inbox/123456789012345678")) == CloudRoute.storageAccount(scoped))
        precondition(BotConfig.linked(serverSource: api, source: users))
        precondition(!BotConfig.linked(serverSource: api, source: base.appendingPathComponent("users").absoluteString))
        let change = LiveRefresh.url(users, after: String(repeating: "a", count: 24))!
        precondition(route.request(URLRequest(url: change))?.url?.path == scoped.path + "/changes/users")
        var verified = route
        verified.member = MemberGrant(id: "123456789012345678", key: key, guild_id: extra.id)
        let scopedConfig = URLRequest(url: scoped.appendingPathComponent("config"))
        precondition(verified.request(scopedConfig)?.value(forHTTPHeaderField: "X-CordPeek-Member") != nil)
        verified.member = MemberGrant(id: "123456789012345678", key: key, guild_id: "123456789012345678")
        precondition(verified.request(scopedConfig) == nil)
        let cloud = route.request(original)!
        precondition(cloud.url?.host == "bot.example.workers.dev")
        precondition(cloud.value(forHTTPHeaderField: "Authorization") == "Bearer " + key)
        precondition(route.request(URLRequest(url: base.appendingPathComponent("pair"))) == nil)
        let revision = String(repeating: "a", count: 24)
        let changes = LiveRefresh.url(base.appendingPathComponent("users").absoluteString, after: revision)!
        precondition(route.request(URLRequest(url: changes))?.url?.query == "after=" + revision)
        for host in ["example.org", "api.lanyard.rest", "example.ts.net.attacker.org", "discord.com"] {
            precondition(route.request(URLRequest(url: URL(string: "https://\(host)/v1/config")!)) == nil)
        }
        for origin in ["http://bot.example.workers.dev", "https://bot.example.workers.dev.other.org",
                       "https://bot.example.workers.dev/path", "https://user@bot.example.workers.dev"] {
            precondition(CloudRoute(origin: origin, key: key).request(original) == nil)
        }
        var migrated = route
        migrated.backup = "https://device.example.ts.net"
        let primary = URLRequest(url: cloud.url!)
        var requests = [URLRequest]()
        _ = try await BotTransport.send(primary, route: migrated) { request in
            requests.append(request)
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!)
        }
        precondition(requests.count == 2 && requests.last?.url == original.url)
        precondition(requests.last?.value(forHTTPHeaderField: "Authorization") == nil)
        for status in [200, 401, 429, 502, -1] {
            var calls = 0
            _ = try await BotTransport.send(original, route: route) { request in
                calls += 1
                if calls == 1 {
                    precondition(request.url == cloud.url)
                    if status == -1 { throw URLError(.cannotConnectToHost) }
                } else {
                    precondition(request.url == original.url)
                    precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
                }
                let code = calls == 1 ? status : 200
                return (Data(), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
            }
            precondition(calls == ([200, 401].contains(status) ? 1 : 2))
        }
    }

    @MainActor static func checkInboxInteractions() async throws {
        let domain = "inbox-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(domain)
        defer {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: dir)
        }
        let guild = "100000000000000001", other = "100000000000000002"
        let room = "200000000000000001", secondRoom = "200000000000000002"
        func post(_ id: Int, server: String = guild, channel: String = room) -> InboxPost {
            let message = String(300000000000000000 + id)
            let link = URL(string: "https://discord.com/channels/\(server)/\(channel)/\(message)")!
            return InboxPost(id: message, server: "Server", channel: "General", author: "Mio",
                             text: "hello", attachment: false, date: .now, link: link)
        }
        let items = [post(4), post(1), post(2), post(3, channel: secondRoom)]
        let extra = post(5, server: other)
        let source = InboxFeed(posts: items, configured: true)
        func unread(_ feed: InboxFeed) -> [String] {
            feed.unread(ReadPosts.ids(in: defaults), in: defaults).map(\.id)
        }
        ReadPosts.mark([items[0].id], in: defaults)
        precondition(unread(source) == items.dropFirst().map(\.id))
        let batch = InboxPosition.batch(items)
        precondition(batch.split(separator: ",").count == 2)
        InboxPosition.advanceAll(batch, in: defaults)
        precondition(unread(source).isEmpty)
        precondition(!post(6).position!.isRead(in: defaults))
        precondition(!extra.position!.isRead(in: defaults))
        InboxPosition.advanceAll(InboxPosition.batch([items[1], extra]), in: defaults)
        precondition(extra.position!.isRead(in: defaults) && items[0].position!.isRead(in: defaults))
        precondition(InboxPosition(compact: "wrong") == nil)
        precondition(InboxPosition(compact: "1.2.3") == nil)
        var first = ServerRecord(target: guild, title: "One", guildAPI: "https://example.org/v1/guilds")
        first.subscriptions = [InboxChannel(id: room, name: "General")]
        var second = ServerRecord(target: other, title: "Two", guildAPI: "https://example.org/v1/servers/\(other)/guilds")
        second.subscriptions = [InboxChannel(id: secondRoom, name: "Games")]
        let now = Date()
        var requests = 0
        var credentials = CloudRoute(origin: "https://example.org", key: String(repeating: "a", count: 64))
        func snapshot(_ delay: TimeInterval, pin: String?) async -> InboxSnapshot {
            await InboxSnapshot.load([first, second], pinned: pin, directory: dir, defaults: defaults,
                                     now: now.addingTimeInterval(delay), route: { _ in credentials }) { records in
                requests += 1
                return InboxFeed(posts: records.count == 2 ? items + [extra] : items, configured: true)
            }
        }
        let initial = await snapshot(0, pin: first.id)
        precondition(requests == 1 && initial.feed.posts.count == items.count)
        InboxSnapshot.didRead(at: now.addingTimeInterval(2), in: defaults)
        let cached = await snapshot(3, pin: first.id)
        precondition(requests == 1 && cached.fetched == initial.fetched && unread(cached.feed).isEmpty)
        let all = await snapshot(4, pin: nil)
        precondition(requests == 2 && all.feed.posts.count == 5)
        InboxSnapshot.didRead(at: now.addingTimeInterval(5), in: defaults)
        _ = await snapshot(6, pin: nil)
        precondition(requests == 2)
        credentials.member = MemberGrant(id: guild, key: String(repeating: "b", count: 64), guild_id: guild)
        _ = await snapshot(7, pin: first.id)
        precondition(requests == 3)
        InboxSnapshot.didRead(at: now.addingTimeInterval(8), in: defaults)
        first.mentionsOnly = true
        _ = await snapshot(9, pin: first.id)
        precondition(requests == 4)
        InboxSnapshot.didRead(at: now.addingTimeInterval(10), in: defaults)
        InboxSnapshot.forceRefresh(in: defaults)
        _ = await snapshot(11, pin: first.id)
        precondition(requests == 5)
        InboxSnapshot.didRead(at: now.addingTimeInterval(320), in: defaults)
        _ = await snapshot(321, pin: first.id)
        precondition(requests == 6)
        let missing = await snapshot(322, pin: "removed")
        precondition(requests == 6 && !missing.feed.configured)
        for file in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            let text = try String(contentsOf: file, encoding: .utf8)
            precondition(!text.contains(credentials.key) && !text.contains(credentials.member!.key))
        }
    }

    @MainActor static func checkSourcesAndInbox() throws {
        let id = "123456789012345678", user = "234567890123456789", other = "345678901234567890"
        let code = String(repeating: "b", count: 64)
        let link = Registration("https://bot.example.org/#invite=" + code)!
        precondition(link.invite == code && link.base.absoluteString == "https://bot.example.org/v1")
        for invalid in ["http://example.org", "https://x:y@bot.example.org", "https://example.org/?key=a",
                        "https://example.org/#invite=foo", "https://example.org/v1/users"] {
            precondition(Registration(invalid) == nil)
        }
        let route = CloudRoute(origin: link.origin, key: code)
        let url = link.base.appendingPathComponent("inbox").appendingPathComponent(other)
        precondition(route.request(URLRequest(url: url))?.value(forHTTPHeaderField: "Authorization") == "Bearer " + code)
        precondition(route.request(URLRequest(url: URL(string: "https://unrelated.org/v1/config")!)) == nil)
        precondition(ServerRecord.publicTarget("https://discord.com/channels/\(id)/\(other)") != nil)
        precondition(ServerRecord.publicTarget("https://discord.com.evil.org/channels/\(id)/\(other)") == nil)
        let domain = "test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(id, forKey: "target")
        defaults.set(other, forKey: "second")
        defaults.set(user, forKey: "groupIDs")
        defaults.set("https://a.example.org/v1/users", forKey: "source")
        defaults.set("https://a.example.org/v1/guilds", forKey: "serverSource")
        var book = ServerBook.load(defaults)
        precondition(book.servers.count == 2 && book.favorites == [user] && book.lanyard.isEmpty)
        let initial = book.selected
        let channel = InboxChannel(id: other, name: "general")
        var server = ServerRecord(target: other, title: "Another", guildAPI: "https://b.example.org/v1/guilds",
                                  favorites: [id], subscriptions: [channel], mentionID: user, mentionsOnly: true)
        var clean = ServerBook()
        clean.selectServer(server)
        precondition(clean.activity == server.id)
        var independent = ServerBook(lanyard: [user])
        independent.selectServer(server)
        independent.selectServer(server)
        precondition(independent.activity.isEmpty && independent.favorites == [user])
        precondition(server.channelChoices(nil) == [channel] && server.channelChoices([]) == [channel])
        let renamed = InboxChannel(id: other, name: "renamed")
        precondition(server.channelChoices([renamed]) == [renamed])
        precondition(ServerRecord.publicTarget("https://discord.com/channels/\(id)") == id)
        book.selectServer(server)
        precondition(book.selected == server.id && book.activity == initial)
        book.lanyard = [other]
        book.selected = server.id
        book.save(defaults)
        precondition(ServerBook.load(defaults) == book && book.servers.count == 3)
        let shared = WidgetSettings(favorites: book.favorites, source: book.source, first: other, second: id,
                                    serverSource: server.guildAPI, label: "", filter: "", shortcut: false,
                                    language: "en", book: book)
        precondition(shared.scope(nil)?.favorites == [id])
        precondition(shared.scope(nil, forActivity: true)?.favorites == [user])
        precondition(shared.scope("lanyard", forActivity: true)?.favorites == [other])
        precondition(shared.scope(server.id, forActivity: true)?.source == "https://b.example.org/v1/users")
        precondition(shared.scope("removed") == nil)
        book.remove(initial)
        precondition(book.favorites == [id] && book.lanyard == [other])
        let raw = """
        {"guild_id":"\(other)","channel_id":"\(other)","name":"general","posts":[
         {"id":"\(user)","author":"A","text":"hello","timestamp":12,"attachment":false,"mentions":["\(user)"]},
         {"id":"\(id)","author":"B","text":"","timestamp":10,"attachment":true,"mentions":[]}]}
        """
        let box = try JSONDecoder().decode(ChannelPosts.self, from: Data(raw.utf8))
        precondition(box.entries(server: server, channel: channel)?.map(\.id) == [user])
        precondition(box.entries(server: server, channel: InboxChannel(id: id, name: "x")) == nil)
        server.mentionsOnly = false
        let posts = box.entries(server: server, channel: channel)!
        precondition(posts.count == 2 && posts[1].body(.en) == "Attachment")
        precondition(posts[0].link.path == "/channels/\(other)/\(other)/\(user)")
        ReadPosts.mark([user], in: defaults)
        let feed = InboxFeed(posts: posts)
        precondition(feed.unread(ReadPosts.ids(in: defaults), in: defaults).map(\.id) == [id])
        ReadPosts.mark([id], in: defaults)
        precondition(feed.unread(ReadPosts.ids(in: defaults), in: defaults).isEmpty)
        let marker = posts[0].position!
        marker.advance(in: defaults)
        precondition(marker.isRead(in: defaults) && posts[1].position!.isRead(in: defaults))
        posts[1].position!.advance(in: defaults)
        precondition(marker.isRead(in: defaults))
        let newer = InboxPosition(URL(string: "https://discord.com/channels/\(other)/\(other)/\(other)")!)!
        precondition(!newer.isRead(in: defaults))
        let adjacent = InboxPosition(URL(string: "https://discord.com/channels/\(other)/\(user)/\(id)")!)!
        precondition(!adjacent.isRead(in: defaults))
        precondition(InboxPosition(URL(string: "https://fake.example/channels/\(other)/\(other)/\(other)")!) == nil)
        precondition(feed.unread([], in: defaults).isEmpty)
        let verification = String(repeating: "a", count: 32)
        precondition(BotTransport.linkCode(verification.uppercased()) == verification)
        precondition(BotTransport.linkCode("CordPeek → Inbox\n" + verification) == verification)
        precondition(BotTransport.linkCode("FAKE " + verification) == nil)
        precondition(BotTransport.linkCode(code) == nil)
        var personal = route
        personal.member = MemberGrant(id: user, key: code, guild_id: other)
        precondition(personal.request(URLRequest(url: url))?.value(forHTTPHeaderField: "X-CordPeek-Member") == user + "." + code)
        let sameGuild = link.base.appendingPathComponent("guilds/" + other)
        let otherGuild = link.base.appendingPathComponent("guilds/" + id)
        precondition(personal.request(URLRequest(url: sameGuild))?.value(forHTTPHeaderField: "X-CordPeek-Member") == user + "." + code)
        precondition(personal.request(URLRequest(url: otherGuild))?.value(forHTTPHeaderField: "X-CordPeek-Member") == nil)
        let lockedData = Data(#"{"id":"10","name":"Room","locked":true}"#.utf8)
        let locked = try JSONDecoder().decode(Guild.Channel.self, from: lockedData)
        precondition(locked.locked == true)
        let publicAPI = link.base.appendingPathComponent("users/" + id)
        precondition(personal.request(URLRequest(url: publicAPI))?.value(forHTTPHeaderField: "X-CordPeek-Member") == nil)
    }

    static func checkWidgetSharing() throws {
        let ids = (0..<6).map { String(123456789012345670 + $0) }
        let source = "https://example.org/v1/users"
        let shared = WidgetSettings(favorites: ids, source: source, first: ids[0], second: ids[1],
                                    serverSource: "https://example.org/v1/guilds",
                                    label: "Test", filter: "A", shortcut: false, language: "ja")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        precondition(WidgetStore.read(from: url) == nil)
        precondition(WidgetStore.save(shared, to: url))
        precondition(WidgetStore.read(from: url) == shared)
        let firstPage = shared.activity(large: true, position: 1)
        precondition(firstPage.source == source && firstPage.target == ids.prefix(4).joined(separator: ","))
        precondition(shared.activity(large: true, position: 2).target == ids.suffix(2).joined(separator: ","))
        precondition(shared.activity(large: false, position: 3).target == ids[2])
        for invalid in [Int.min, 0, ids.count + 1, Int.max] {
            precondition(shared.activity(large: false, position: invalid).target.isEmpty)
            precondition(shared.activity(large: true, position: invalid).target == firstPage.target)
        }
        // The selected ID wins over a legacy position, regardless of the favorite order.
        let pin = shared.activity(large: false, position: 1, memberID: ids[2])
        precondition(pin.target == ids[2] && pin.source == source)
        precondition(shared.activity(large: true, position: 1, memberID: ids[2]).target == firstPage.target)
        let otherID = "987654321098765432"
        precondition(shared.activity(large: false, position: 1, memberID: otherID).target.isEmpty)
        // Individual large widgets can mix groups without filling empty slots.
        let picks = [ids[5], ids[0], ids[4], ids[2]]
        let custom = shared.activity(large: true, position: 2, memberID: ids[1], largeMemberIDs: picks)
        precondition(custom.target == picks.joined(separator: ",") && custom.source == source)
        let partial = shared.activity(large: true, position: 1, largeMemberIDs: [ids[3], ids[3], otherID, ids[1]])
        precondition(partial.target == [ids[3], ids[1]].joined(separator: ","))
        precondition(shared.activity(large: true, position: 1, largeMemberIDs: []).target.isEmpty)
        precondition(shared.activity(large: true, position: 1, largeMemberIDs: ids).target == firstPage.target)
        precondition(shared.activity(large: false, position: 2, largeMemberIDs: picks).target == ids[1])
        let roster = """
        {"name":"Guild","presence_count":1,"channels":[],"members":[
          {"id":"\(ids[2])","username":"あお","bot":false},
          {"id":"\(otherID)","username":"Not starred","bot":false}]}
        """
        let members = try JSONDecoder().decode(Guild.self, from: Data(roster.utf8)).members
        let user = Presence.User(id: ids[1], username: "ao", global_name: "あお", avatar: nil)
        let presence = Presence(discord_user: user, discord_status: "offline", activities: [],
                                spotify: nil, listening_to_spotify: false)
        var named = shared
        named.names = FavoriteName.collect(favorites: ids, members: members,
                                           people: ActivityList(profiles: [Profile(presence: presence)]))
        precondition(named.names?.count == 2 && named.names?[otherID] == nil)
        precondition(named.names?[ids[1]]?.username == "ao")
        precondition(named.names?[ids[2]]?.display == "あお")
        precondition(WidgetStore.save(named, to: url))
        precondition(WidgetStore.save(shared, to: url))
        precondition(WidgetStore.read(from: url) == named)
        let reordered = WidgetSettings(favorites: [ids[2], ids[0]], source: source, first: ids[0], second: "",
                                       serverSource: "", label: "", filter: "", shortcut: false, language: "ja")
        precondition(reordered.activity(large: false, position: 1).target == ids[2])
        precondition(reordered.activity(large: false, position: 2).target == ids[0])
        precondition(reordered.activity(large: false, position: 3).target.isEmpty)
        precondition(reordered.activity(large: false, position: 2, memberID: ids[2]).target == ids[2])
        precondition(reordered.activity(large: false, position: 2, memberID: ids[1]).target.isEmpty)
        let remaining = reordered.activity(large: true, position: 1, largeMemberIDs: picks)
        precondition(remaining.target == [ids[0], ids[2]].joined(separator: ","))
        precondition(reordered.activity(large: true, position: 1, largeMemberIDs: [ids[5]]).target.isEmpty)
        precondition(WidgetStore.save(reordered, to: url))
        precondition(WidgetStore.read(from: url)?.names?[ids[1]] == nil)
        precondition(shared.server(second: false).source == shared.serverSource)
        precondition(shared.server(second: true).target == ids[1] && shared.server(second: true).source.isEmpty)
        precondition(shared.displayLanguage(.system) == .ja && shared.displayLanguage(.en) == .en)
        let cleared = WidgetSettings(favorites: [], source: source, first: "", second: "", serverSource: "",
                                     label: "", filter: "", shortcut: false, language: "system")
        precondition(WidgetStore.save(cleared, to: url))
        precondition(WidgetStore.read(from: url)?.activity(large: true, position: 1).target == "")
        try Data("invalid".utf8).write(to: url)
        precondition(WidgetStore.read(from: url) == nil)

        let adjusted = WidgetStore.group + ".ABCD123456"
        let plist = ["Entitlements": ["com.apple.security.application-groups": ["group.other", adjusted]]]
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let profile = Data([0x30, 0x82]) + xml + Data([0xff])
        precondition(WidgetStore.candidates(profile: profile, bundleID: nil) == [adjusted, WidgetStore.group])
        precondition(WidgetStore.candidates(profile: nil, bundleID: "dev.app.ABCD123456").first == adjusted)
        precondition(WidgetStore.candidates(profile: nil, bundleID: nil) == [WidgetStore.group])
    }

    static func checkRotation() {
        let now = Date()
        let ids = ["a", "b", "c", "d"]
        let active: [String: FavoritePriority] = ["a": .offline, "b": .online, "c": .online, "d": .offline]
        let cycle = FavoriteRotation.cycle(favorites: ids, priorities: active, at: now, previous: nil)
        let plan = cycle.upcoming(at: now)
        precondition(Set(plan) == ["b", "c"])
        precondition(zip(plan, plan.dropFirst()).allSatisfy { $0.0 != $0.1 })
        let repeated = FavoriteRotation.cycle(favorites: ids, priorities: active, at: now.addingTimeInterval(60), previous: cycle)
        precondition(repeated.upcoming(at: now.addingTimeInterval(60)) == plan)
        precondition(repeated.nextSwitch(after: now.addingTimeInterval(63)) == now.addingTimeInterval(300))
        precondition(repeated.nextSwitch(after: now.addingTimeInterval(300)) == now.addingTimeInterval(600))
        precondition(cycle.upcoming(at: now.addingTimeInterval(300)).first == plan[1])
        let edited = FavoriteRotation.cycle(favorites: ["c"], priorities: [:], at: now, previous: cycle)
        precondition(Set(edited.upcoming(at: now)) == ["c"])
        let empty = FavoriteRotation.cycle(favorites: [], priorities: [:], at: now, previous: edited)
        precondition(empty.upcoming(at: now).isEmpty)
        let next = FavoriteRotation.cycle(favorites: ids, priorities: active, at: now.addingTimeInterval(1200), previous: cycle)
        precondition(next.ids.first != plan[3])
        let changed = FavoriteRotation.cycle(favorites: ids, priorities: ["a": .music, "b": .other, "c": .online, "d": .game],
                                              at: now, previous: cycle)
        precondition(changed.ids == ["d", "a", "b"])
        let offline = FavoriteRotation.cycle(favorites: ids, priorities: ["a": .offline, "b": .offline], at: now, previous: changed)
        precondition(Set(offline.ids) == ["a", "b"])
        let music = ActivityHint(type: 0, name: "Apple Music", end: nil)
        let game = ActivityHint(type: 0, name: "Game", end: nil)
        let ended = ActivityHint(type: 2, name: "Spotify", end: 1)
        let status = ActivityHint(type: 4, name: "Status", end: nil)
        let stream = ActivityHint(type: 1, name: "Stream", end: nil)
        func rank(_ hints: [ActivityHint], hide: String = "") -> FavoritePriority {
            .rank(online: true, hints: hints, at: now, filter: ActivityFilter(hide))
        }
        precondition(rank([music, game]) == .game)
        precondition(rank([music, game], hide: "Game") == .music)
        precondition(rank([status, ended, stream]) == .other)
        precondition(rank([status, ended]) == .online)
    }

    static func checkMusicReload() {
        let now = Date(timeIntervalSince1970: 1000)
        let regular = now.addingTimeInterval(300)
        let end = now.addingTimeInterval(50)
        let first = end.addingTimeInterval(3)
        let retry = end.addingTimeInterval(12)
        precondition(MusicReload.date(fetched: now, regular: regular, ends: []) == regular)
        precondition(MusicReload.date(fetched: now, regular: regular, ends: [regular, now.addingTimeInterval(-30)]) == regular)
        precondition(MusicReload.date(fetched: now, regular: regular, ends: [regular, end, end]) == first)
        precondition(MusicReload.date(fetched: first, regular: regular, ends: [end]) == retry)
        precondition(MusicReload.date(fetched: retry, regular: regular, ends: [end]) == regular)
        let sample = Profile.sample.presence!
        let song = Presence.Track(song: "Song", artist: "A", timestamps: .init(start: nil, end: 1050000))
        let game = Presence.Game(type: 0, name: "Game", details: nil, state: nil,
                                 timestamps: .init(start: nil, end: 1020000))
        let profile = Profile(presence: Presence(discord_user: sample.discord_user, discord_status: "online",
                                                activities: [game], spotify: song, listening_to_spotify: true))
        let list = ActivityList(profiles: [Profile(), profile])
        precondition(list.musicEnds == [end])
        precondition(list.changes(after: now) == [now.addingTimeInterval(20), end])
        precondition(list.tracks(at: now) != list.tracks(at: end))
        precondition(list.tracks(at: end) == [[], []])
    }

    static func checkRosterMusic() throws {
        let now = Date(timeIntervalSince1970: 100)
        let id = "123456789012345678"
        let json = """
        {"data":{"discord_user":{"id":"\(id)","username":"Example"},"discord_status":"online",
         "activities":[{"type":4,"name":"Custom Status","state":"Private"},
                       {"type":2,"name":"BitChord","details":"A very long title (feat. Someone)","state":"Artist",
                        "assets":{"large_image":"mp:external/abc/https/example.org/cover.jpg"},
                        "timestamps":{"start":80000,"end":130000}}],
         "spotify":null,"listening_to_spotify":false}}
        """
        let p = try JSONDecoder().decode(Profile.Response.self, from: Data(json.utf8)).data!
        let visible = p.display(at: now, limit: 2)
        precondition(visible.games.isEmpty && visible.tracks.count == 1 && visible.other.count == 1)
        let track = visible.tracks[0]
        precondition(track.summary == "A very long title (feat. Someone) · Artist")
        precondition(track.coverURL?.absoluteString == "https://media.discordapp.net/external/abc/https/example.org/cover.jpg")
        precondition(track.timestamps.begin == now.addingTimeInterval(-20))
        let end = now.addingTimeInterval(30)
        precondition(track.timestamps.finish == end)
        precondition(ActivityList(profiles: [Profile(presence: p)]).musicEnds == [end])
        precondition(ActivityList(profiles: [Profile(presence: p)]).changes(after: now) == [end])
        precondition(p.display(at: end).tracks.isEmpty && p.display(at: end).other.count == 1)
        let song = RosterActivity.select(p, at: now)!
        precondition(song.kind == .music && song.text == "A very long title (feat. Someone)")
        precondition(RosterActivity.select(p, at: now.addingTimeInterval(30)) == nil)
        let status = p.activities[0]
        let game = Presence.Game(type: 0, name: "Game", details: nil, state: nil, timestamps: nil)
        let artist = Presence.Game(type: 2, name: "Other Player", details: " ", state: "Artist", timestamps: nil)
        let player = Presence.Game(type: 0, name: "Apple Music", details: "Title", state: nil, timestamps: nil)
        let empty = Presence.Game(type: 2, name: "Player", details: nil, state: nil, timestamps: nil)
        func display(_ items: [Presence.Game]) -> Presence.Display {
            Presence(discord_user: p.discord_user, discord_status: "online", activities: items,
                     spotify: nil, listening_to_spotify: false).display(at: now, limit: 2)
        }
        let fallback = display([artist]).tracks[0]
        precondition(fallback.title == "Artist" && fallback.artist == nil && fallback.coverURL == nil)
        precondition(display([empty]).tracks.isEmpty && display([empty]).other.first?.symbol == "music.note")
        for playerName in ["Apple Music", "YouTube Music", "LINE MUSIC", "MusicBee", "Cider", "TIDAL", "foobar2000"] {
            let playing = Presence.Game(type: 0, name: playerName, details: "Track", state: "Artist", timestamps: nil)
            let pair = display([status, playing, game])
            precondition(pair.games.map(\.name) == ["Game"] && pair.tracks.first?.summary == "Track · Artist")
            precondition(pair.other.isEmpty)
        }
        let rhythm = Presence.Game(type: 0, name: "Music Game", details: "Song", state: "Score", timestamps: nil)
        precondition(display([rhythm]).games.count == 1)
        func label(_ items: [Presence.Game], spotify: Bool = false, offline: Bool = false) -> String? {
            let example = Presence(discord_user: p.discord_user, discord_status: offline ? "offline" : "online",
                                   activities: items,
                                   spotify: spotify ? .init(song: "Track", artist: "Name",
                                                           timestamps: .init(start: nil, end: nil)) : nil,
                                   listening_to_spotify: spotify)
            return RosterActivity.select(example, at: now)?.text
        }
        precondition(label([artist, status, game], spotify: true) == "Game")
        precondition(label([artist, status], spotify: true) == "Track")
        precondition(label([artist, status]) == "Artist")
        precondition(label([status, player]) == "Title")
        precondition(label([status, empty]) == nil)
        precondition(label([status]) == nil)
        precondition(label([game], spotify: true, offline: true) == nil)
        precondition(RosterActivity.usersURL("") == nil)
        precondition(RosterActivity.usersURL("https://example.org/unrelated") == nil)
        precondition(RosterActivity.usersURL("https://example.org/v1/guilds")?.absoluteString == "https://example.org/v1/users")
        var members: [Guild.Member] = []
        for i in 0..<6 {
            let playing: Guild.Member.Game? = i == 2 ? .init(name: "Game") : nil
            let memberID = String(123456789012345670 + i)
            let state = i == 1 ? "offline" : "online"
            members.append(Guild.Member(channel_id: nil, avatar_url: nil, username: "Example",
                                        status: state, game: playing, id: memberID, bot: i == 4))
        }
        precondition(RosterActivity.lookups(members, limit: 3).map { $0.0 } == [0])
        precondition(RosterActivity.lookups(members, limit: 5).map { $0.0 } == [0, 3])
        var snapshot = Peek(name: "Guild", rows: members)
        snapshot.rowActivities = [0: song, 2: RosterActivity(kind: .game, text: "Game", end: now.addingTimeInterval(1))]
        precondition(snapshot.musicEnds == [end])
        snapshot.rowActivities = [0: song, 1: song, 2: song]
        precondition(snapshot.rowActivity(0, at: now) == song)
        precondition(snapshot.rowActivity(1, at: now) == nil)
        precondition(snapshot.rowActivity(2, at: now)?.kind == .game)
        precondition(snapshot.rowActivity(0, at: now.addingTimeInterval(30)) == nil)
    }
}
