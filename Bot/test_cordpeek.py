import unittest
from types import SimpleNamespace as Obj

import discord
from aiohttp.test_utils import AioHTTPTestCase

from cordpeek import Settings, api, presence

GUILD = 123456789012345678
USER = 234567890123456789
OTHER = 345678901234567890


class Asset:
    key = "abcdef"

    def with_size(self, size):
        return self

    def with_static_format(self, fmt):
        return "https://cdn.discordapp.com/avatars/test.png"


def room(key, visible):
    return Obj(id=key, name="Game" if visible else "Hidden",
               permissions_for=lambda _: Obj(view_channel=visible))


class TestBot(AioHTTPTestCase):
    async def get_application(self):
        self.member = Obj(
            id=USER, bot=False, name="test", display_name="テスト", avatar=Asset(),
            status=discord.Status.online, display_avatar=Asset(), voice=Obj(channel=room(1, True)),
            activities=[
                discord.Activity(name="Game", type=0, application_id=str(OTHER),
                                 assets={"large_image": "123"}, timestamps={"start": 1000},
                                 secrets={"join": "private"}),
                discord.Spotify(session_id="private", details="Test", state="Artist",
                                timestamps={"start": 1100, "end": 2100},
                                assets={"large_image": "spotify:abc"}),
                discord.CustomActivity(name="private")
            ])
        self.members = {USER: self.member, OTHER: Obj(bot=False, status=discord.Status.idle)}
        guild = Obj(name="Guild", me=True, unavailable=False, default_role=True,
                    voice_channels=[room(1, True), room(2, False)],
                    members=self.members.values(), get_member=self.members.get)
        self.gateway = Obj(connected=True, get_guild=lambda key: guild if key == GUILD else None)
        return api(self.gateway, Settings.parse(str(GUILD), str(USER)), "alice@example.org")

    async def get(self, path):
        return await self.client.get(path, headers={"Tailscale-User-Login": "alice@example.org"})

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

    async def test_server(self):
        response = await self.get(f"/v1/guilds/{GUILD}")
        data = await response.json()
        self.assertEqual(data["presence_count"], 2)
        self.assertEqual(len(data["members"]), 1)
        self.assertEqual(data["members"][0]["channel_id"], "1")
        self.assertNotIn("Hidden", str(data))
        self.member.voice.channel = room(2, False)
        data = await (await self.get(f"/v1/guilds/{GUILD}")).json()
        self.assertIsNone(data["members"][0]["channel_id"])

    async def test_fail_closed(self):
        for path in [f"/v1/users/{OTHER}", f"/v1/guilds/{OTHER}", "/v1/users/foo"]:
            self.assertEqual((await self.get(path)).status, 404)
        self.members.pop(USER)
        self.assertEqual((await self.get("/v1/config")).status, 409)
        self.gateway.connected = False
        for path in ["/health", "/v1/config", f"/v1/users/{USER}", f"/v1/guilds/{GUILD}"]:
            self.assertEqual((await self.get(path)).status, 503)

    async def test_settings(self):
        for ids in ["", "invalid", "123", " ".join(str(USER+i) for i in range(5))]:
            with self.assertRaises(ValueError):
                Settings.parse(str(GUILD), ids)
