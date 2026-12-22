"""Read-only Discord Gateway bridge. Publish loopback only over a private HTTPS network."""
import asyncio
import json
import hashlib
import logging
import os
import re
import secrets
import time
from dataclasses import dataclass
from pathlib import Path

import discord
from aiohttp import ClientError, web


@dataclass(frozen=True)
class Settings:
    guild: int
    initial_favorites: tuple[int, ...] = ()
    inbox: bool = False
    channels: tuple[int, ...] = ()

    @classmethod
    def parse(cls, guild, users="", *, inbox=False, channels=""):
        ids = list(dict.fromkeys(users.replace(",", " ").split()))
        if not re.fullmatch(r"[1-9][0-9]{14,19}", guild):
            raise ValueError("Set GUILD_ID to the numeric Discord server ID.")
        # Older installations supplied a startup list. It is never an access check.
        initial = [int(i) for i in ids if re.fullmatch(r"[1-9][0-9]{14,19}", i)]
        listed = channels.replace(",", " ").split()
        if channels.strip() and (not listed or not all(re.fullmatch(r"[1-9][0-9]{14,19}", i) for i in listed)):
            raise ValueError("Check INBOX_CHANNEL_IDS")
        return cls(int(guild), tuple(initial[:4]), inbox, tuple(map(int, listed)))


def avatar_fields(member):
    # discord.py 2.7.1 exposes the global decoration on Member.avatar_decoration.
    # The server-specific override is only available in the cached member payload.
    plate = next((c.static.key for c in member.collectibles
                  if c.type == discord.CollectibleType.nameplate), None)
    override = getattr(member, "_avatar_decoration_data", None) or {}
    key = override.get("asset")
    if not key and member.avatar_decoration:
        key = member.avatar_decoration.key
    return {
        "nameplate": plate,
        "avatar_url": str(member.display_avatar.with_size(128).with_format("png")),
        "avatar_decoration_data": {"asset": key} if key else None,
    }


class ProfileBanners:
    """Share bounded REST lookups across the app, widgets and both listeners."""
    def __init__(self, client):
        self.client = client
        self.cache = {}
        self.pending = {}
        self.slots = asyncio.Semaphore(4)

    async def fetch(self, uid):
        async with self.slots:
            user = await self.client.fetch_user(uid)
            return user.banner.key if user.banner else None

    async def refresh(self, uid):
        try:
            key = await asyncio.wait_for(self.fetch(uid), timeout=1.5)
            ttl = 300
        except (discord.DiscordException, ClientError, OSError, asyncio.TimeoutError):
            # Optional artwork must never make an activity unavailable.
            key, ttl = None, 30
        finally:
            self.pending.pop(uid, None)
        if len(self.cache) >= 512:
            self.cache.pop(next(iter(self.cache)))
        self.cache[uid] = (time.monotonic() + ttl, key)
        return key

    async def get(self, uid):
        expires, key = self.cache.get(uid, (0, None))
        if expires > time.monotonic():
            return key
        if uid not in self.pending:
            self.pending[uid] = asyncio.create_task(self.refresh(uid))
        return await asyncio.shield(self.pending[uid])


def presence(member, global_banner=None):
    activities = []
    track = None
    for activity in member.activities:
        if member.status == discord.Status.offline:
            break
        kind = activity.type.value
        if kind not in (0, 1, 2, 3, 4, 5):
            continue
        info = activity.to_dict()
        times = {k: v for k, v in (info.get("timestamps") or {}).items()
                 if k in ("start", "end") and isinstance(v, int) and v > 0}
        assets = {k: str(v) for k, v in (info.get("assets") or {}).items()
                  if k in ("large_image", "small_image") and v}
        # Discord may deliver a generic listening activity without Spotify session metadata.
        if kind == 2 and activity.name == "Spotify" and info.get("details"):
            cover = assets.get("large_image", "")
            art = ("https://i.scdn.co/image/" + cover[8:]
                   if re.fullmatch(r"spotify:[A-Za-z0-9]+", cover) else None)
            track = {"song": info["details"], "artist": info.get("state") or "",
                     "timestamps": times, "album_art_url": art}
            track_id = info.get("sync_id") or getattr(activity, "track_id", None)
            if isinstance(track_id, str) and re.fullmatch(r"[A-Za-z0-9]{22}", track_id):
                track["track_id"] = track_id
            continue
        name = activity.name
        if kind == 4:
            name = info.get("state") or name
            emoji = getattr(activity, "emoji", None)
            if emoji and not emoji.id:
                name = (emoji.name + " " + (name or "")).strip()
        if not name:
            continue
        item = {"type": kind, "name": name, "timestamps": times, "assets": assets}
        for key in ("details", "state"):
            if info.get(key) and info[key] != name:
                item[key] = info[key]
        if info.get("application_id"):
            item["application_id"] = str(info["application_id"])
        activities.append(item)
    banner = member.guild_banner
    return {
        "discord_user": {"id": str(member.id), "username": member.name,
                         "global_name": member.display_name,
                         "banner": banner.key if banner else global_banner,
                         "banner_guild_id": str(member.guild.id) if banner else None,
                         "avatar": member.avatar.key if member.avatar else None,
                         **avatar_fields(member)},
        "discord_status": str(member.status),
        "activities": activities, "listening_to_spotify": track is not None, "spotify": track,
    }


def server(guild):
    # Only include rooms visible to both the bot and the everyone role.
    channels = {c.id: c.name for c in guild.voice_channels
                if c.permissions_for(guild.me).view_channel
                and c.permissions_for(guild.default_role).view_channel}
    members = []
    online = 0
    for member in guild.members:
        voice = member.voice
        room = voice.channel.id if voice and voice.channel else None
        if not member.bot and member.status != discord.Status.offline:
            online += 1
        # Rich activity is fetched separately when the owner selects a member.
        game = next((a.name for a in member.activities if a.type == discord.ActivityType.playing
                     and a.name), None) if member.status != discord.Status.offline else None
        members.append({"id": str(member.id), "bot": member.bot,
                        "username": member.display_name, "status": str(member.status),
                        **avatar_fields(member),
                        "channel_id": str(room) if room in channels else None,
                        "game": {"name": game} if game else None})
    members.sort(key=lambda m: (m["bot"], m["status"] == "offline", m["username"].casefold()))
    return {"name": guild.name, "presence_count": online, "partial": not guild.chunked,
            "member_favorites": True,
            "icon_url": str(guild.icon.with_size(128).with_format("png")) if guild.icon else None,
            "banner_url": str(guild.banner.with_size(1024).with_format("png")) if guild.banner else None,
            "channels": [{"id": str(i), "name": name} for i, name in channels.items()],
            "members": members}


class Changes:
    """Wake all listeners for a topic without retaining any activity history."""
    def __init__(self):
        self.revision = secrets.token_hex(12)
        self.event = asyncio.Event()

    def notify(self):
        self.revision = secrets.token_hex(12)
        self.event.set()
        self.event = asyncio.Event()

    async def wait(self, revision, timeout=22):
        if self.revision == revision:
            try:
                await asyncio.wait_for(self.event.wait(), timeout)
            except asyncio.TimeoutError:
                pass
        return self.revision


class Gateway(discord.Client):
    connected = False

    def changed(self, member):
        if member and member.guild.id == self.settings.guild:
            self.changes["guilds"].notify()
            if not member.bot:
                self.changes["users"].notify()

    async def on_presence_update(self, before, after):
        self.changed(after)

    async def on_guild_update(self, before, after):
        if after.id == self.settings.guild:
            self.changes["guilds"].notify()

    async def on_member_update(self, before, after):
        self.changed(after)

    async def on_user_update(self, before, after):
        guild = self.get_guild(self.settings.guild)
        if guild:
            self.changed(guild.get_member(after.id))

    async def on_member_join(self, member):
        self.changed(member)

    async def on_member_remove(self, member):
        if member.guild.id == self.settings.guild:
            self.banners.cache.pop(member.id, None)
        self.changed(member)

    async def on_voice_state_update(self, member, before, after):
        if member and member.guild.id == self.settings.guild:
            self.changes["guilds"].notify()

    def wake_all(self):
        for topic in self.changes.values():
            topic.notify()

    async def on_ready(self):
        self.connected = True
        self.wake_all()
        logging.info("Discord ready")

    async def on_resumed(self):
        self.connected = True
        self.wake_all()

    async def on_disconnect(self):
        self.connected = False
        self.wake_all()


def valid_origin(raw):
    return bool(re.fullmatch(r"https://(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}", raw))


@dataclass(frozen=True)
class Pairing:
    origin: str
    key: str

    @classmethod
    def load(cls):
        directory = os.getenv("CREDENTIALS_DIRECTORY")
        if not directory:
            return None
        path = Path(directory) / "cordpeek-pairing"
        if not path.exists():
            return None
        data = json.loads(path.read_text())
        if (not valid_origin(data["origin"])
                or not re.fullmatch(r"[0-9a-f]{64}", data["key"])):
            raise ValueError("Invalid CordPeek pairing")
        return cls(data["origin"], data["key"])


def inbox_channels(guild, settings):
    if not settings.inbox:
        return {}
    result = {}
    for channel in guild.text_channels:
        if settings.channels and channel.id not in settings.channels:
            continue
        if channel.is_nsfw():
            continue
        bot = channel.permissions_for(guild.me)
        public = channel.permissions_for(guild.default_role)
        if bot.view_channel and bot.read_message_history and public.view_channel and public.read_message_history:
            result[channel.id] = channel
    return result


def post(message):
    return {
        "id": str(message.id), "author": message.author.display_name,
        "timestamp": message.created_at.timestamp(),
        "text": message.clean_content[:500],
        "attachment": bool(message.attachments),
        "mentions": [str(user.id) for user in message.mentions],
    }


def redeem(authorization, path=Path("/run/cordpeek/invite")):
    # Only an operator can create a short-lived invitation. Never log its value.
    if not re.fullmatch(r"Invite [0-9a-f]{64}", authorization):
        return False
    try:
        expiry, expected = path.read_text().split()
        digest = hashlib.sha256(authorization[7:].encode()).hexdigest()
        if not 0 < int(expiry) - time.time() <= 600 or not secrets.compare_digest(expected, digest):
            return False
        path.unlink()
        return True
    except (ValueError, OSError):
        return False


def api(client, settings, login, pairing=None, *, cloud=False):
    app = web.Application()
    if not cloud:
        client.settings = settings
        client.banners = ProfileBanners(client)
        client.changes = {"users": Changes(), "guilds": Changes()}

    def reply(data, status=200, topic=None):
        headers = {"Cache-Control": "no-store"}
        if topic:
            headers["X-CordPeek-Revision"] = client.changes[topic].revision
        return web.json_response(data, status=status, headers=headers)

    async def get(request):
        if cloud and request.path == "/v1/enroll":
            if not pairing or not redeem(request.headers.get("Authorization", "")):
                return reply({"error": "invalid_invitation"}, 401)
            return reply({"key": pairing.key})
        if cloud:
            supplied = request.headers.get("Authorization", "").encode()
            if not pairing or not secrets.compare_digest(supplied, ("Bearer " + pairing.key).encode()):
                return reply({"error": "access_denied"}, 401)
        elif request.path != "/health" and (not login or request.headers.get("Tailscale-User-Login") != login):
            return reply({"error": "access_denied"}, 403)
        if request.path == "/v1/pair":
            if cloud or not pairing or request.headers.get("X-CordPeek-Pair") != "1":
                return reply({"error": "not_found"}, 404)
            return reply({"origin": pairing.origin, "key": pairing.key})
        guild = client.get_guild(settings.guild)
        if not client.connected or not guild or guild.unavailable or not guild.me:
            return reply({"error": "gateway_or_guild_unavailable"}, 503)
        if request.path == "/health":
            return reply({"ready": True})
        if request.path == "/v1/config":
            valid = [str(i) for i in settings.initial_favorites
                     if (m := guild.get_member(i)) and not m.bot]
            config = {"guild_id": str(settings.guild), "user_ids": valid, "name": guild.name}
            if settings.inbox:
                config["inbox_channels"] = [{"id": str(c.id), "name": c.name}
                                             for c in inbox_channels(guild, settings).values()]
            return reply(config)
        if "channel" in request.match_info:
            cid = request.match_info["channel"]
            if not re.fullmatch(r"[1-9][0-9]{14,19}", cid):
                return reply({"error": "not_found"}, 404)
            channel = inbox_channels(guild, settings).get(int(cid))
            if channel is None:
                return reply({"error": "not_found"}, 404)
            async def recent():
                return [post(m) async for m in channel.history(limit=30) if not m.is_system()]
            try:
                posts = await asyncio.wait_for(recent(), timeout=6)
            except (discord.Forbidden, discord.NotFound):
                return reply({"error": "not_found"}, 404)
            except (discord.DiscordException, ClientError, OSError, asyncio.TimeoutError):
                return reply({"error": "unavailable"}, 503)
            if (not client.connected or client.get_guild(settings.guild) is not guild or
                    guild.unavailable or not guild.me or inbox_channels(guild, settings).get(int(cid)) is not channel):
                return reply({"error": "not_found"}, 404)
            return reply({"guild_id": str(guild.id), "channel_id": cid, "name": channel.name, "posts": posts})
        if "topic" in request.match_info:
            topic = request.match_info["topic"]
            revision = await client.changes[topic].wait(request.query.get("after"))
            return reply({"revision": revision})
        key = request.match_info["id"]
        if request.match_info["kind"] == "guilds":
            if key == str(settings.guild):
                return reply(server(guild), topic="guilds")
        elif re.fullmatch(r"[1-9][0-9]{14,19}", key):
            member = guild.get_member(int(key))
            if member and not member.bot:
                banner = None
                if not member.guild_banner:
                    banner = await client.banners.get(member.id)
                    # Recheck access and snapshot presence after the REST call.
                    if not client.connected or client.get_guild(settings.guild) is not guild or guild.unavailable or not guild.me:
                        return reply({"error": "gateway_or_guild_unavailable"}, 503)
                    member = guild.get_member(int(key))
                    if not member or member.bot:
                        return reply({"error": "not_found"}, 404)
                return reply({"success": True, "data": presence(member, banner)}, topic="users")
        return reply({"error": "not_found"}, 404)

    if not cloud:
        app.router.add_post("/v1/pair", get)
    else:
        app.router.add_post("/v1/enroll", get)
    app.router.add_get("/v1/inbox/{channel}", get)
    app.router.add_get("/health", get)
    app.router.add_get("/v1/config", get)
    app.router.add_get("/v1/changes/{topic:users|guilds}", get)
    app.router.add_get("/v1/{kind:users|guilds}/{id}", get)
    return app


async def main():
    token = os.environ.get("DISCORD_TOKEN", "").strip()
    if not token:
        raise SystemExit("Missing DISCORD_TOKEN")
    settings = Settings.parse(os.getenv("GUILD_ID", ""), os.getenv("USER_IDS", ""),
                              inbox=os.getenv("INBOX_ENABLED") == "1",
                              channels=os.getenv("INBOX_CHANNEL_IDS", ""))
    login = os.environ.get("TAILSCALE_LOGIN", "").strip()
    pairing = Pairing.load()
    if not pairing and not login:
        raise SystemExit("No service credentials. Run cordpeek-setup.")
    intents = discord.Intents(guilds=True, members=True, presences=True, voice_states=True,
                              message_content=settings.inbox)
    async with Gateway(intents=intents, max_messages=None) as client:
        runner = web.AppRunner(api(client, settings, login, pairing), access_log=None)
        public = None
        await runner.setup()
        try:
            await web.TCPSite(runner, "127.0.0.1", 8787).start()
            if pairing:
                public = web.AppRunner(api(client, settings, None, pairing, cloud=True), access_log=None)
                await public.setup()
                await web.TCPSite(public, "127.0.0.1", 8788).start()
            await client.start(token)
        finally:
            if public:
                await public.cleanup()
            await runner.cleanup()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    try:
        asyncio.run(main())
    except discord.LoginFailure:
        raise SystemExit("Bot login failed. Check DISCORD_TOKEN.") from None
    except discord.PrivilegedIntentsRequired:
        raise SystemExit("Check Presence and Server Members intents, plus Message Content when Inbox is enabled.") from None
    except KeyboardInterrupt:
        pass
