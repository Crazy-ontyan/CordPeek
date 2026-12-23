import asyncio
import unittest
import os
import json
import tempfile
from pathlib import Path
from unittest.mock import AsyncMock, patch
from types import SimpleNamespace as Obj
from copy import copy

import discord
from aiohttp.test_utils import AioHTTPTestCase, TestClient, TestServer

from cordpeek import InboxLinks, main, valid_origin, redeem, Gateway, Pairing, Settings, api, presence

GUILD = 123456789012345678
USER = 234567890123456789
OTHER = 345678901234567890


class Asset:
    key = "abcdef"

    def with_size(self, size):
        return self

    def with_format(self, fmt):
        return "https://cdn.discordapp.com/avatars/test.png"


def room(key, visible):
    return Obj(id=key, name="Game" if visible else "Hidden",
               permissions_for=lambda _: Obj(view_channel=visible))


class TestBot(AioHTTPTestCase):
    async def get_application(self):
        self.member = Obj(
            guild=Obj(id=GUILD), guild_banner=None, collectibles=[],
            id=USER, bot=False, name="test", display_name="テスト", avatar=Asset(), avatar_decoration=None,
            status=discord.Status.online, display_avatar=Asset(), voice=Obj(channel=room(1, True)),
            activities=[
                discord.Activity(name="Game", type=0, application_id=str(OTHER),
                                 assets={"large_image": "123"}, timestamps={"start": 1000},
                                 secrets={"join": "private"}),
                discord.Spotify(session_id="private", details="Test", state="Artist",
                                timestamps={"start": 1100, "end": 2100},
                                assets={"large_image": "spotify:abc"}),
                discord.CustomActivity(name="Shared status")
            ])
        self.members = {USER: self.member}
        for i in range(8):
            member = copy(self.member)
            member.id = OTHER+i
            member.voice = None
            member.bot = i == 7
            member.status = discord.Status.idle if i in (0, 7) else discord.Status.offline
            self.members[member.id] = member
        guild = Obj(name="Guild", icon=None, banner=None, chunked=True, me=True, unavailable=False, default_role=True,
                    voice_channels=[room(1, True), room(2, False)],
                    members=self.members.values(), get_member=self.members.get)
        self.gateway = Obj(connected=True, get_guild=lambda key: guild if key == GUILD else None)
        self.gateway.fetch_user = AsyncMock(return_value=Obj(banner=None))
        self.pair = Pairing("https://bot.example.workers.dev", "a" * 64)
        return api(self.gateway, Settings.parse(str(GUILD), str(USER)), "alice@example.org", self.pair)

    async def test_url_only_startup(self):
        # Use the environment written by the installer, with no legacy login.
        with tempfile.TemporaryDirectory() as folder:
            env = {"DISCORD_TOKEN": "test", "GUILD_ID": str(GUILD), "CREDENTIALS_DIRECTORY": folder}
            with patch.dict(os.environ, env, clear=True):
                with self.assertRaisesRegex(SystemExit, "No service credentials"):
                    await main()
                Path(folder, "cordpeek-pairing").write_text(json.dumps({
                    "origin": "https://bot.example.org", "key": self.pair.key
                }))
                with patch("cordpeek.Gateway") as gateway, patch("cordpeek.web.TCPSite") as site:
                    site.return_value.start = AsyncMock()
                    gateway.return_value.__aenter__.return_value = self.gateway
                    self.gateway.start = AsyncMock()
                    await main()
                    self.gateway.start.assert_awaited_once_with("test")
                    self.assertEqual([call.args[1:] for call in site.call_args_list],
                                     [("127.0.0.1", 8787), ("127.0.0.1", 8788)])
                local = api(self.gateway, self.gateway.settings, "", self.pair)
                async with TestClient(TestServer(local)) as client:
                    self.assertEqual((await client.get("/health")).status, 200)
                    self.assertEqual((await client.get("/v1/config")).status, 403)

    async def test_cloud_separation(self):
        owner = {"Tailscale-User-Login": "alice@example.org", "X-CordPeek-Pair": "1"}
        auth = {"Authorization": "Bearer " + self.pair.key}
        self.assertEqual((await self.client.post("/v1/pair", headers=auth)).status, 403)
        data = await (await self.client.post("/v1/pair", headers=owner)).json()
        self.assertEqual(data["key"], self.pair.key)
        cloud = api(self.gateway, self.gateway.settings, None, self.pair, cloud=True)
        async with TestClient(TestServer(cloud)) as remote:
            self.assertEqual((await remote.post("/v1/pair", headers=owner)).status, 404)
            self.assertEqual((await remote.get("/v1/config", headers=owner)).status, 401)
            self.assertEqual((await remote.get("/health")).status, 401)
            response = await remote.get("/v1/config", headers=auth)
            self.assertEqual(response.status, 200)
            self.assertNotIn(self.pair.key, await response.text())
            guild = await remote.get(f"/v1/guilds/{GUILD}", headers=auth)
            self.assertEqual(guild.headers["X-CordPeek-Revision"], self.gateway.changes["guilds"].revision)

    async def get(self, path):
        return await self.client.get(path, headers={"Tailscale-User-Login": "alice@example.org"})

    async def test_change_notifications(self):
        response = await self.get(f"/v1/users/{USER}")
        revision = response.headers["X-CordPeek-Revision"]
        topic = self.gateway.changes["users"]
        self.assertEqual(await topic.wait(revision, timeout=0.01), revision)
        url = f"/v1/changes/users?after={revision}"
        self.assertEqual((await self.client.get(url)).status, 403)
        pending = asyncio.create_task(self.get(url))
        await asyncio.sleep(0.02)
        self.assertFalse(pending.done())
        Gateway.changed(self.gateway, Obj(guild=Obj(id=OTHER), id=USER, bot=False))
        Gateway.changed(self.gateway, Obj(guild=Obj(id=GUILD), id=OTHER, bot=True))
        self.assertEqual(topic.revision, revision)
        Gateway.changed(self.gateway, Obj(guild=Obj(id=GUILD), id=OTHER, bot=False))
        changed = await asyncio.wait_for(pending, 2)
        self.assertNotEqual((await changed.json())["revision"], revision)
        # A change before the next poll should also return immediately.
        late = await asyncio.wait_for(self.get(url), timeout=2)
        self.assertEqual((await late.json())["revision"], topic.revision)

    async def test_access(self):
        self.assertEqual((await self.client.get("/v1/config")).status, 403)
        response = await self.client.get(f"/v1/users/{USER}", headers={"Tailscale-User-Login": "wrong"})
        self.assertEqual(response.status, 403)

    async def test_config_and_presence(self):
        cfg = await (await self.get("/v1/config")).json()
        self.assertEqual(cfg, {"name": "Guild", "guild_id": str(GUILD), "user_ids": [str(USER)]})
        response = await self.get(f"/v1/users/{USER}")
        self.assertEqual(response.headers["Cache-Control"], "no-store")
        data = (await response.json())["data"]
        self.assertNotIn("private", str(data))
        self.assertEqual(data["activities"][0]["application_id"], str(OTHER))
        self.assertEqual(data["activities"][0]["timestamps"]["start"], 1000)
        self.assertEqual(data["spotify"]["album_art_url"], "https://i.scdn.co/image/abc")
        self.assertEqual(data["spotify"]["artist"], "Artist")
        self.member.status = discord.Status.offline
        self.assertFalse(presence(self.member)["activities"])
        self.assertFalse(presence(self.member)["listening_to_spotify"])

    async def test_rich_presence(self):
        self.assertEqual(presence(self.member)["activities"][1]["name"], "Shared status")
        self.member.activities = [
            discord.Game(name="Game"),
            discord.Activity(type=2, name="Spotify", details="Track", state="Artist"),
            discord.Activity(type=3, name="Watching", details="Episode"),
            discord.Activity(type=1, name="Stream", url="https://private.example"),
            discord.Activity(type=5, name="Competition"),
        ]
        data = presence(self.member)
        self.assertEqual(data["spotify"]["song"], "Track")
        self.assertEqual(data["spotify"]["timestamps"], {})
        self.assertEqual([a["type"] for a in data["activities"]], [0, 3, 1, 5])
        self.assertNotIn("private", str(data))
        self.member.activities = []
        self.assertFalse(presence(self.member)["activities"])
        self.assertIsNone(presence(self.member)["spotify"])

    async def test_server(self):
        response = await self.get(f"/v1/guilds/{GUILD}")
        data = await response.json()
        self.assertTrue(data["member_favorites"])
        self.assertEqual(data["presence_count"], 2)
        self.assertEqual(len(data["members"]), 9)
        self.assertEqual(sum(m["bot"] for m in data["members"]), 1)
        self.assertFalse(data["partial"])
        self.assertEqual(data["members"][-2]["status"], "offline")
        self.assertNotIn("Shared status", str(data))
        self.assertNotIn("Artist", str(data))
        self.assertEqual([item["type"] for item in data["members"][0]["hints"]], [0, 2])
        self.assertEqual(data["members"][-1]["hints"], [])
        self.assertEqual(data["members"][0]["channel_id"], "1")
        self.assertNotIn("Hidden", str(data))
        self.member.voice.channel = room(2, False)
        data = await (await self.get(f"/v1/guilds/{GUILD}")).json()
        self.assertIsNone(data["members"][0]["channel_id"])

    async def test_avatar_decoration(self):
        async def check(expected):
            roster = await (await self.get(f"/v1/guilds/{GUILD}")).json()
            profile = await (await self.get(f"/v1/users/{USER}")).json()
            for item in (roster["members"][0], profile["data"]["discord_user"]):
                self.assertEqual(item["avatar_url"], "https://cdn.discordapp.com/avatars/test.png")
                self.assertEqual(item["avatar_decoration_data"], expected)

        await check(None)
        self.member.avatar_decoration = discord.Asset._from_avatar_decoration(None, "a_123")
        await check({"asset": "a_123"})
        self.member._avatar_decoration_data = {"asset": "a_456", "sku_id": "private"}
        await check({"asset": "a_456"})
        self.member._avatar_decoration_data = None
        await check({"asset": "a_123"})
        self.member.avatar_decoration = None
        await check(None)

    async def test_profile_banners(self):
        path = f"/v1/users/{USER}"
        fetch = self.gateway.fetch_user
        fetch.return_value = Obj(banner=Obj(key="a_global"))

        async def profile():
            return (await (await self.get(path)).json())["data"]["discord_user"]

        await self.get(f"/v1/guilds/{GUILD}")
        self.member.guild_banner = Obj(key="custom")
        user = await profile()
        self.assertEqual((user["banner"], user["banner_guild_id"]), ("custom", str(GUILD)))
        fetch.assert_not_awaited()
        self.member.guild_banner = None
        first, second = await asyncio.gather(profile(), profile())
        self.assertEqual(first, second)
        self.assertEqual((first["banner"], first["banner_guild_id"]), ("a_global", None))
        self.assertEqual(await profile(), first)
        fetch.assert_awaited_once_with(USER)
        self.member.guild_banner = Obj(key="new")
        self.assertEqual((await profile())["banner"], "new")
        self.member.guild_banner = None
        self.gateway.banners.cache[USER] = (0, "a_global")
        fetch.return_value = Obj(banner=None)
        self.assertIsNone((await profile())["banner"])
        self.assertIsNone((await profile())["banner"])
        self.assertEqual(fetch.await_count, 2)

    async def test_profile_banner_unavailable(self):
        self.gateway.fetch_user.side_effect = asyncio.TimeoutError()
        for _ in range(2):
            response = await self.get(f"/v1/users/{USER}")
            data = (await response.json())["data"]
            self.assertIsNone(data["discord_user"]["banner"])
            self.assertEqual(data["spotify"]["song"], "Test")
        self.gateway.fetch_user.assert_awaited_once_with(USER)

    async def test_profile_banner_access(self):
        await self.get(f"/v1/users/{OTHER+7}")
        await self.get(f"/v1/users/{OTHER+10}")
        self.gateway.fetch_user.assert_not_awaited()

        async def departed(uid):
            self.members.pop(uid)
            return Obj(banner=Obj(key="unavailable"))

        self.gateway.fetch_user.side_effect = departed
        self.assertEqual((await self.get(f"/v1/users/{USER}")).status, 404)

    async def test_nameplate_and_track(self):
        self.member.collectibles = [discord.Collectible(state=None, type="nameplate",
            data={"label": "private", "asset": "nameplates/demo/", "sku_id": "123", "palette": "teal"})]
        self.member.activities[1] = discord.Spotify(session_id="private", details="Song", state="A",
                                                    sync_id="a"*22, timestamps={"start": 100, "end": 200})
        data = presence(self.member)
        self.assertEqual(data["discord_user"]["nameplate"], "nameplates/demo/")
        self.assertEqual(data["spotify"]["track_id"], "a"*22)
        self.assertNotIn("private", str(data))
        roster = await (await self.get(f"/v1/guilds/{GUILD}")).json()
        self.assertEqual(roster["members"][0]["nameplate"], "nameplates/demo/")

    async def test_icon(self):
        path = f"/v1/guilds/{GUILD}"
        self.assertIsNone((await (await self.get(path)).json())["icon_url"])
        guild = self.gateway.get_guild(GUILD)
        guild.id = GUILD
        guild.icon = discord.Asset._from_guild_icon(None, GUILD, "a_abcdef")
        revision = self.gateway.changes["guilds"].revision
        await Gateway.on_guild_update(self.gateway, None, guild)
        self.assertNotEqual(self.gateway.changes["guilds"].revision, revision)
        self.assertEqual((await (await self.get(path)).json())["icon_url"],
                         f"https://cdn.discordapp.com/icons/{GUILD}/a_abcdef.png?size=128")

    async def test_banner(self):
        path = f"/v1/guilds/{GUILD}"
        guild = self.gateway.get_guild(GUILD)
        self.assertIsNone((await (await self.get(path)).json())["banner_url"])
        guild.banner = discord.Asset._from_guild_image(None, GUILD, "a_abcdef", path="banners")
        self.assertEqual((await (await self.get(path)).json())["banner_url"],
                         f"https://cdn.discordapp.com/banners/{GUILD}/a_abcdef.png?size=1024")
        guild.banner = None
        self.assertIsNone((await (await self.get(path)).json())["banner_url"])

    async def test_unlisted_member_and_removal(self):
        path = f"/v1/users/{OTHER}"
        self.assertEqual((await self.client.get(path)).status, 403)
        response = await self.get(path)
        self.assertEqual(response.status, 200)
        self.assertEqual((await response.json())["data"]["discord_user"]["id"], str(OTHER))
        self.members.pop(OTHER)
        self.assertEqual((await self.get(path)).status, 404)

    async def test_fail_closed(self):
        for path in [f"/v1/users/{OTHER+7}", f"/v1/users/{OTHER+10}", f"/v1/guilds/{OTHER}", "/v1/users/foo"]:
            self.assertEqual((await self.get(path)).status, 404)
        self.members.pop(USER)
        self.assertEqual((await (await self.get("/v1/config")).json())["user_ids"], [])
        self.gateway.connected = False
        for path in ["/health", "/v1/config", f"/v1/users/{USER}", f"/v1/guilds/{GUILD}"]:
            self.assertEqual((await self.get(path)).status, 503)

    async def test_inbox(self):
        guild = self.gateway.get_guild(GUILD)
        guild.id = GUILD
        permission = Obj(view_channel=True, read_message_history=True)
        room_id = OTHER
        async def history(*, limit):
            self.assertEqual(limit, 30)
            yield Obj(id=USER, author=Obj(display_name="Demo"), created_at=Obj(timestamp=lambda: 1111),
                      clean_content="x"*900, mentions=[Obj(id=USER)], attachments=[], is_system=lambda: False)
        room = Obj(id=room_id, name="general", history=history, is_nsfw=lambda: False,
                   permissions_for=lambda _: permission)
        guild.text_channels = [room]
        url = f"/v1/inbox/{room_id}"
        self.assertEqual((await self.get(url)).status, 404)
        settings = Settings(GUILD, inbox=True)
        app = api(self.gateway, settings, None, self.pair, cloud=True)
        auth = {"Authorization": "Bearer " + self.pair.key}
        async with TestClient(TestServer(app)) as remote:
            self.assertEqual((await remote.get(url)).status, 401)
            data = await (await remote.get("/v1/config", headers=auth)).json()
            self.assertEqual(data["inbox_channels"], [{"id": str(room_id), "name": "general"}])
            post = (await (await remote.get(url, headers=auth)).json())["posts"][0]
            self.assertEqual(len(post["text"]), 500)
            self.assertEqual(post["mentions"], [str(USER)])
            self.assertEqual((await remote.get(f"/v1/inbox/{USER}", headers=auth)).status, 404)
            room.overwrites = {USER: Obj(view_channel=False, read_message_history=None)}
            self.assertEqual((await remote.get(url, headers=auth)).status, 404)
            room.overwrites = {}
            permission.read_message_history = False
            self.assertEqual((await remote.get(url, headers=auth)).status, 404)
            permission.read_message_history = True
            room.is_nsfw = lambda: True
            self.assertEqual((await remote.get(url, headers=auth)).status, 404)
            room.is_nsfw = lambda: False
            async def revoked(*, limit):
                permission.view_channel = False
                async for item in history(limit=limit):
                    yield item
            room.history = revoked
            self.assertEqual((await remote.get(url, headers=auth)).status, 404)
        with self.assertRaises(ValueError):
            Settings.parse(str(GUILD), inbox=True, channels="invalid")

    async def test_personal_inbox(self):
        gateway = self.gateway
        guild = gateway.get_guild(GUILD)
        guild.id = GUILD
        guild.me, guild.default_role = Obj(id=OTHER + 20), Obj(id=GUILD)
        access = {guild.me.id, USER}
        def permissions(member):
            return Obj(view_channel=member.id in access, read_message_history=member.id in access,
                       manage_threads=False)
        async def history(*, limit):
            if False:
                yield
        def make_room(id):
            return Obj(id=id, name="test", history=history, is_nsfw=lambda: False, permissions_for=permissions)
        room = make_room(OTHER)
        thread = make_room(OTHER+3)
        thread.parent_id = room.id
        thread.parent = room
        thread.is_private = lambda: True
        thread.fetch_member = AsyncMock(side_effect=lambda uid: Obj(id=uid))
        guild.text_channels = [room]
        guild.voice_channels = [make_room(OTHER+1)]
        guild.stage_channels = [make_room(OTHER+2)]
        guild.threads = [thread]
        settings = Settings(GUILD, inbox=True)
        gateway.command_id = "987"
        auth = {"Authorization": "Bearer " + self.pair.key}
        endpoint = f"/v1/inbox/{room.id}"
        with tempfile.TemporaryDirectory() as state:
            links = gateway.links = InboxLinks(Path(state))
            interaction = Obj(data={"name": "cordpeek", "id": "987"}, user=self.member, guild_id=GUILD,
                              type=discord.InteractionType.application_command,
                              response=Obj(send_message=AsyncMock()))
            await Gateway.on_interaction(gateway, interaction)
            self.assertTrue(interaction.response.send_message.await_args.kwargs["ephemeral"])
            code = next(iter(links.codes))
            self.assertIn(code, interaction.response.send_message.await_args.args[0])
            app = api(gateway, settings, None, self.pair, cloud=True)
            async with TestClient(TestServer(app)) as remote:
                self.assertEqual((await remote.get(endpoint, headers=auth)).status, 404)
                self.assertEqual((await remote.post("/v1/member", headers={"X-CordPeek-Code": code})).status, 401)
                claim = dict(auth, **{"X-CordPeek-Code": code})
                grant = await (await remote.post("/v1/member", headers=claim)).json()
                self.assertEqual(grant["id"], str(USER))
                self.assertEqual((await remote.post("/v1/member", headers=claim)).status, 403)
                token = grant["id"] + "." + grant["key"]
                linked = dict(auth, **{"X-CordPeek-Member": token})
                self.assertIs(InboxLinks(Path(state)).resolve(guild, token), self.member)
                fake = dict(auth, **{"X-CordPeek-Member": str(OTHER) + "." + grant["key"]})
                self.assertEqual((await remote.get(endpoint, headers=fake)).status, 403)
                conf = await (await remote.get("/v1/config", headers=linked)).json()
                self.assertEqual([c["id"] for c in conf["inbox_channels"]], [str(OTHER+i) for i in range(4)])
                self.assertEqual((await remote.get(endpoint, headers=linked)).status, 200)
                thread.fetch_member = AsyncMock(side_effect=discord.ClientException("no access"))
                self.assertEqual((await remote.get(f"/v1/inbox/{thread.id}", headers=linked)).status, 404)
                for who in (USER, guild.me.id):
                    access.remove(who)
                    self.assertEqual((await remote.get(endpoint, headers=linked)).status, 404)
                    access.add(who)
                async def revoke_during_read(*, limit):
                    access.remove(USER)
                    if False:
                        yield
                room.history = revoke_during_read
                self.assertEqual((await remote.get(endpoint, headers=linked)).status, 404)
                access.add(USER)
                interaction.data["options"] = [{"name": "unlink", "value": True}]
                await Gateway.on_interaction(gateway, interaction)
                self.assertEqual((await remote.get(endpoint, headers=linked)).status, 403)

    async def test_locked_voice(self):
        guild = self.gateway.get_guild(GUILD)
        guild.id = GUILD
        guild.me, guild.default_role = Obj(id=OTHER+11), Obj(id=GUILD)
        access = {guild.me.id, USER}
        def permissions(member):
            return Obj(view_channel=member.id in access, read_message_history=False, connect=False)
        room = Obj(id=OTHER, name="Private voice", permissions_for=permissions)
        guild.voice_channels = [room]
        self.member.voice = Obj(channel=room)
        with tempfile.TemporaryDirectory() as state:
            links = self.gateway.links = InboxLinks(Path(state))
            grant = links.exchange(guild, links.issue(GUILD, USER))
            auth = {"Authorization": "Bearer " + self.pair.key}
            linked = dict(auth, **{"X-CordPeek-Member": str(USER) + "." + grant["key"]})
            app = api(self.gateway, Settings(GUILD, inbox=True), None, self.pair, cloud=True)
            async with TestClient(TestServer(app)) as remote:
                async def get(headers, visible):
                    response = await remote.get(f"/v1/guilds/{GUILD}", headers=headers)
                    data = await response.json()
                    member = next(m for m in data["members"] if m["id"] == str(USER))
                    self.assertEqual(member["channel_id"], str(OTHER) if visible else None)
                    if visible:
                        self.assertEqual(data["channels"], [{"id": str(OTHER), "name": room.name, "locked": True}])
                    else:
                        self.assertEqual(data["channels"], [])
                        self.assertNotIn(room.name, str(data))
                await get(auth, False)
                await get(linked, True)
                access.add(GUILD)  # Everyone can see it but cannot connect.
                await get(auth, False)
                for who in (USER, guild.me.id):
                    access.remove(who)
                    await get(linked, False)
                    access.add(who)
                links.revoke(GUILD, USER)
                self.assertEqual((await remote.get(f"/v1/guilds/{GUILD}", headers=linked)).status, 403)

    async def test_joined_servers(self):
        gateway = self.gateway
        first = gateway.get_guild(GUILD)
        first.id = GUILD
        second = copy(first)
        second.id, second.name = OTHER, "Second"
        second.members = [self.member]
        second.get_member = lambda uid: self.member if uid == USER else None
        gateway.guilds = [first, second]
        gateway.get_guild = {GUILD: first, OTHER: second}.get
        root = f"/v1/servers/{OTHER}"
        self.assertEqual((await self.get(root + "/config")).status, 404)
        self.assertEqual(len((await (await self.get("/v1/servers")).json())["servers"]), 1)
        settings = Settings(GUILD, (USER,), discover=True)
        api(gateway, settings, None, self.pair)
        auth = {"Authorization": "Bearer " + self.pair.key}
        async with TestClient(TestServer(api(gateway, settings, None, self.pair, cloud=True))) as client:
            self.assertEqual((await client.get("/v1/servers")).status, 401)
            async def get(path):
                return await client.get(path, headers=auth)
            listing = await (await get("/v1/servers")).json()
            self.assertEqual([(s["id"], s["primary"]) for s in listing["servers"]],
                             [(str(GUILD), True), (str(OTHER), False)])
            config = await (await get(root + "/config")).json()
            self.assertEqual((config["guild_id"], config["user_ids"]), (str(OTHER), []))
            self.assertEqual((await get(root + f"/guilds/{GUILD}")).status, 404)
            self.assertEqual((await get(root + f"/users/{OTHER}")).status, 404)
            response = await get(root + f"/guilds/{OTHER}")
            self.assertEqual((await response.json())["name"], "Second")
            previous = gateway.changes["guilds"].revision
            Gateway.changed(gateway, Obj(guild=second, bot=False))
            self.assertEqual(previous, gateway.changes["guilds"].revision)
            self.assertNotEqual(response.headers["X-CordPeek-Revision"], gateway.extra_changes[OTHER]["guilds"].revision)
            gateway.guilds.remove(second)
            gateway.get_guild = {GUILD: first}.get
            self.assertEqual((await get(root + "/config")).status, 503)
            self.assertEqual((await get("/v1/config")).status, 200)

    async def test_personal_grants_are_per_server(self):
        guild = self.gateway.get_guild(GUILD)
        guild.id = GUILD
        second = copy(guild)
        second.id = OTHER
        with tempfile.TemporaryDirectory() as state:
            links = InboxLinks(Path(state))
            code = links.issue(GUILD, USER)
            other = links.issue(OTHER, USER)
            self.assertIsNone(links.exchange(second, code))
            token = str(USER) + "." + links.exchange(guild, code)["key"]
            token2 = str(USER) + "." + links.exchange(second, other)["key"]
            self.assertIsNone(links.resolve(second, token))
            self.assertIsNone(links.resolve(guild, token2))
            links.forget(OTHER)
            self.assertIsNone(links.resolve(second, token2))
            self.assertIs(links.resolve(guild, token), self.member)

    async def test_link_expiry_and_rotation(self):
        guild = self.gateway.get_guild(GUILD)
        guild.id = GUILD
        with tempfile.TemporaryDirectory() as state:
            links = InboxLinks(Path(state))
            with patch("cordpeek.time.monotonic", return_value=10):
                old = links.issue(GUILD, USER)
            with patch("cordpeek.time.monotonic", return_value=611):
                self.assertIsNone(links.exchange(guild, old))
            grant = links.exchange(guild, links.issue(GUILD, USER))
            token = str(USER) + "." + grant["key"]
            self.assertIs(links.resolve(guild, token), self.member)
            links.exchange(guild, links.issue(GUILD, USER))
            self.assertIsNone(links.resolve(guild, token))

    async def test_invitation_expires_and_cannot_be_replayed(self):
        import hashlib
        import tempfile
        from pathlib import Path
        import time
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "code"
            digest = hashlib.sha256(b"a"*64).hexdigest()
            valid = "Invite " + "a"*64
            path.write_text("0 " + digest)
            self.assertFalse(redeem(valid, path))
            path.write_text(f"{int(time.time())+500} {digest}")
            self.assertFalse(redeem("Invite " + "b"*64, path))
            self.assertTrue(redeem(valid, path))
            self.assertFalse(redeem(valid, path))

    async def test_registration_origin(self):
        self.assertTrue(valid_origin("https://bot.example.org"))
        for invalid in ["https://x:y@example.org", "http://example.org", "https://example.org/a",
                        "https://example.org?key=secret", "https://example.org#tag", "https://."]:
            self.assertFalse(valid_origin(invalid))

    async def test_settings(self):
        self.assertEqual(Settings.parse(str(GUILD)).initial_favorites, ())
        self.assertEqual(Settings.parse(str(GUILD), f"{USER},{USER},bad").initial_favorites, (USER,))
        for bad in ["", "invalid", "123"]:
            with self.assertRaises(ValueError):
                Settings.parse(bad)
