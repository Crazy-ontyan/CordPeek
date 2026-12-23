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
    discover: bool = False

    def allows(self, guild):
        return self.discover or self.guild == guild

    @classmethod
    def parse(cls, guild, users="", *, inbox=False, channels="", discover=False):
        ids = list(dict.fromkeys(users.replace(",", " ").split()))
        if not re.fullmatch(r"[1-9][0-9]{14,19}", guild):
            raise ValueError("Set GUILD_ID to the numeric Discord server ID.")
        # Older installations supplied a startup list. It is never an access check.
        initial = [int(i) for i in ids if re.fullmatch(r"[1-9][0-9]{14,19}", i)]
        listed = channels.replace(",", " ").split()
        if channels.strip() and (not listed or not all(re.fullmatch(r"[1-9][0-9]{14,19}", i) for i in listed)):
            raise ValueError("Check INBOX_CHANNEL_IDS")
        return cls(int(guild), tuple(initial[:4]), inbox, tuple(map(int, listed)), discover)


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


def locked_room(channel, everyone):
    perms = channel.permissions_for(everyone)
    if not perms.view_channel or not getattr(perms, "connect", True):
        return True
    return any(o.view_channel is False or o.connect is False
               for o in getattr(channel, "overwrites", {}).values())


def activity_hints(member):
    # Only share app names, types and expiry. Never put song details or custom text in the roster.
    if member.bot or member.status == discord.Status.offline:
        return []
    hints = []
    for activity in member.activities:
        kind = activity.type.value
        if kind not in (0, 1, 2, 3, 5) or not activity.name:
            continue
        item = {"type": kind, "name": activity.name}
        end = (activity.to_dict().get("timestamps") or {}).get("end")
        if isinstance(end, int) and end > 0:
            item["end"] = end
        hints.append(item)
    return hints


def server(guild, viewer=None):
    # Voice presence needs visibility, not the ability to join or read chat history.
    channels = {}
    for room in [*guild.voice_channels, *getattr(guild, "stage_channels", ())]:
        if not room.permissions_for(guild.me).view_channel:
            continue
        locked = locked_room(room, guild.default_role)
        if viewer is None:
            if locked:
                continue
        elif not room.permissions_for(viewer).view_channel:
            continue
        channels[room.id] = {"id": str(room.id), "name": room.name, "locked": locked}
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
                        "game": {"name": game} if game else None, "hints": activity_hints(member)})
    members.sort(key=lambda m: (m["bot"], m["status"] == "offline", m["username"].casefold()))
    return {"name": guild.name, "presence_count": online, "partial": not guild.chunked,
            "member_favorites": True,
            "icon_url": str(guild.icon.with_size(128).with_format("png")) if guild.icon else None,
            "banner_url": str(guild.banner.with_size(1024).with_format("png")) if guild.banner else None,
            "channels": list(channels.values()),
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


def guild_topics(client, gid):
    if gid == client.settings.guild:
        return client.changes
    if gid not in client.extra_changes:
        client.extra_changes[gid] = {"users": Changes(), "guilds": Changes()}
    return client.extra_changes[gid]


def command_for(client, gid):
    if gid == client.settings.guild:
        return getattr(client, "command_id", None)
    return client.extra_commands.get(gid)


class Gateway(discord.Client):
    connected = False
    links = None
    command_id = None

    async def on_interaction(self, interaction):
        data = interaction.data or {}
        gid = interaction.guild_id
        if (not self.links or not gid or not self.settings.allows(gid) or not command_for(self, gid)
                or interaction.type != discord.InteractionType.application_command
                or data.get("name") != "cordpeek" or str(data.get("id")) != str(command_for(self, gid))
                or interaction.user.bot):
            return
        user = interaction.user.id
        if any(o.get("name") == "unlink" and o.get("value") is True for o in data.get("options", [])):
            self.links.revoke(gid, user)
            text = "CordPeekの個人連携を解除しました。 / Personal link revoked."
        else:
            code = self.links.issue(gid, user)
            text = ("CordPeek → 受信箱 → サーバー → 本人確認に貼り付けてください。10分間・1回限り有効。"
                    "他人に渡さないでください。\n"
                    "Paste in CordPeek → Inbox → Server → Verify account. One use, 10 minutes. "
                    "Keep private. Linking replaces your previous device.\n" + chr(96) + code + chr(96))
        await interaction.response.send_message(text, ephemeral=True, allowed_mentions=discord.AllowedMentions.none())

    def changed(self, member):
        if member and self.settings.allows(member.guild.id):
            guild_topics(self, member.guild.id)["guilds"].notify()
            if not member.bot:
                guild_topics(self, member.guild.id)["users"].notify()

    async def on_presence_update(self, before, after):
        self.changed(after)

    async def on_guild_update(self, before, after):
        if self.settings.allows(after.id):
            guild_topics(self, after.id)["guilds"].notify()

    async def on_member_update(self, before, after):
        self.changed(after)

    async def on_user_update(self, before, after):
        for guild in self.guilds:
            if self.settings.allows(guild.id):
                self.changed(guild.get_member(after.id))

    async def on_guild_channel_update(self, before, after):
        if self.settings.allows(after.guild.id):
            guild_topics(self, after.guild.id)["guilds"].notify()

    async def on_guild_role_update(self, before, after):
        if self.settings.allows(after.guild.id):
            guild_topics(self, after.guild.id)["guilds"].notify()

    async def on_member_join(self, member):
        self.changed(member)

    async def on_member_remove(self, member):
        if self.settings.allows(member.guild.id):
            self.banners.cache.pop(member.id, None)
            if self.links:
                self.links.revoke(member.guild.id, member.id)
        self.changed(member)

    async def on_voice_state_update(self, member, before, after):
        if member and self.settings.allows(member.guild.id):
            guild_topics(self, member.guild.id)["guilds"].notify()

    def wake_all(self):
        for topics in (self.changes, *self.extra_changes.values()):
            for topic in topics.values():
                topic.notify()

    async def register_command(self, gid):
        if not self.links or not self.settings.allows(gid) or command_for(self, gid):
            return
        try:
            result = await self.http.upsert_guild_command(self.application_id, gid, LINK_COMMAND)
            if gid == self.settings.guild:
                self.command_id = result["id"]
            else:
                self.extra_commands[gid] = result["id"]
        except discord.HTTPException as exc:
            logging.warning("Inbox command unavailable (%s)", exc.status)

    async def on_guild_join(self, guild):
        await self.register_command(guild.id)

    async def on_guild_available(self, guild):
        if self.connected:
            await self.register_command(guild.id)

    async def on_guild_remove(self, guild):
        if not self.settings.allows(guild.id):
            return
        for topic in guild_topics(self, guild.id).values():
            topic.notify()
        self.extra_changes.pop(guild.id, None)
        self.extra_commands.pop(guild.id, None)
        if guild.id == self.settings.guild:
            self.command_id = None
        if self.links:
            self.links.forget(guild.id)

    async def on_ready(self):
        self.connected = True
        self.wake_all()
        for guild in self.guilds:
            await self.register_command(guild.id)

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


class InboxLinks:
    """Single-use codes in memory. Store only the hash of each linked device key."""
    def __init__(self, directory):
        self.directory = directory
        self.codes = {}

    def issue(self, guild, member):
        now = time.monotonic()
        self.codes = {code: pair for code, pair in self.codes.items()
                      if pair[2] > now and pair[:2] != (guild, member)}
        code = secrets.token_hex(16)
        self.codes[code] = (guild, member, now + 600)
        return code

    def file(self, guild, member):
        return self.directory / f"inbox-{int(guild)}-{int(member)}.sha256"

    def revoke(self, guild, member):
        self.codes = {k: v for k, v in self.codes.items() if v[:2] != (guild, member)}
        self.file(guild, member).unlink(missing_ok=True)

    def forget(self, guild):
        self.codes = {k: v for k, v in self.codes.items() if v[0] != guild}
        for grant in self.directory.glob(f"inbox-{int(guild)}-*.sha256"):
            grant.unlink(missing_ok=True)

    def exchange(self, guild, code):
        if not re.fullmatch(r"[0-9a-f]{32}", code):
            return None
        issued, member_id, expiry = self.codes.get(code, (None, None, 0))
        if issued != guild.id:
            return None
        del self.codes[code]
        if expiry <= time.monotonic():
            return None
        member = guild.get_member(member_id)
        if not member or member.bot:
            return None
        key = secrets.token_hex(32)
        path = self.file(guild.id, member_id)
        new = path.with_suffix(".new")
        new.write_text(hashlib.sha256(key.encode()).hexdigest())
        new.replace(path)
        return {"id": str(member_id), "key": key, "guild_id": str(guild.id)}

    def resolve(self, guild, token):
        match = re.fullmatch(r"([1-9][0-9]{14,19})\.([0-9a-f]{64})", token)
        if not match:
            return None
        member = guild.get_member(int(match[1]))
        if not member or member.bot:
            return None
        try:
            expected = self.file(guild.id, member.id).read_text().strip()
        except OSError:
            return None
        if secrets.compare_digest(expected, hashlib.sha256(match[2].encode()).hexdigest()):
            return member


LINK_COMMAND = {
    "name": "cordpeek", "type": 1,
    "description": "Link your CordPeek inbox / 自分の受信箱を連携",
    "options": [{"type": 5, "name": "unlink", "description": "Revoke access / 連携を解除"}],
}


def inbox_candidates(guild, settings, viewer=None):
    if not settings.inbox:
        return []
    rooms = list(guild.text_channels)
    if viewer is not None:
        for group in ("voice_channels", "stage_channels", "threads"):
            rooms.extend(getattr(guild, group, ()))
    return rooms


def allowed(guild, settings, channel, viewer):
    if not settings.inbox or not guild.me:
        return False
    parent = getattr(channel, "parent_id", None)
    if settings.channels and channel.id not in settings.channels and parent not in settings.channels:
        return False
    if parent is not None and (not channel.parent or viewer is None):
        return False
    if channel.is_nsfw():
        return False
    if viewer is None:
        # @everyone can be overridden by a member or role-specific deny.
        for override in getattr(channel, "overwrites", {}).values():
            if override.view_channel is False or override.read_message_history is False:
                return False
    for member in (guild.me, viewer if viewer is not None else guild.default_role):
        perms = channel.permissions_for(member)
        if not perms.view_channel or not perms.read_message_history:
            return False
    return True


async def check_room(guild, settings, channel, viewer):
    if not allowed(guild, settings, channel, viewer):
        return False
    if getattr(channel, "parent_id", None) is not None and channel.is_private():
        # Thread member caches can be incomplete. Never infer access just from the parent.
        for member in (viewer, guild.me):
            if not channel.permissions_for(member).manage_threads:
                try:
                    result = await channel.fetch_member(member.id)
                    if result.id != member.id:
                        return False
                except (discord.DiscordException, ClientError, OSError, asyncio.TimeoutError):
                    return False
    return allowed(guild, settings, channel, viewer)


async def inbox_channels(guild, settings, viewer=None):
    result = []
    for channel in inbox_candidates(guild, settings, viewer):
        if await check_room(guild, settings, channel, viewer):
            parent = getattr(channel, "parent", None)
            name = f"{parent.name} › {channel.name}" if parent else channel.name
            result.append({"id": str(channel.id), "name": name})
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
        client.extra_changes = {}
        client.extra_commands = {}

    def reply(data, status=200, topic=None):
        headers = {"Cache-Control": "no-store"}
        if topic:
            headers["X-CordPeek-Revision"] = topic.revision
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
        if request.path == "/v1/servers":
            if not client.connected:
                return reply({"error": "unavailable"}, 503)
            joined = client.guilds if settings.discover else [client.get_guild(settings.guild)]
            return reply({"servers": [
                {"id": str(g.id), "name": g.name, "primary": g.id == settings.guild}
                for g in joined if g and not g.unavailable and g.me
            ]})
        raw = request.match_info.get("guild", str(settings.guild))
        if not re.fullmatch(r"[1-9][0-9]{14,19}", raw) or not settings.allows(int(raw)):
            return reply({"error": "not_found"}, 404)
        gid = int(raw)
        guild = client.get_guild(gid)
        if not client.connected or not guild or guild.unavailable or not guild.me:
            return reply({"error": "gateway_or_guild_unavailable"}, 503)
        if request.path == "/health":
            return reply({"ready": True})
        topics = guild_topics(client, gid)
        links = getattr(client, "links", None) if cloud and settings.inbox else None
        if request.path.endswith("/member"):
            grant = links.exchange(guild, request.headers.get("X-CordPeek-Code", "")) if links else None
            return reply(grant) if grant else reply({"error": "invalid_code"}, 403)
        token = request.headers.get("X-CordPeek-Member", "")
        viewer = links.resolve(guild, token) if token and links else None
        if token and viewer is None:
            return reply({"error": "link_expired"}, 403)

        def still_valid():
            return (client.connected and client.get_guild(gid) is guild and not guild.unavailable
                    and guild.me and (not token or links.resolve(guild, token) is viewer))

        if request.path.endswith("/config"):
            valid = [str(i) for i in (settings.initial_favorites if gid == settings.guild else ())
                     if (m := guild.get_member(i)) and not m.bot]
            config = {"guild_id": str(gid), "user_ids": valid, "name": guild.name}
            if settings.inbox:
                config["inbox_link"] = bool(links and command_for(client, gid))
                if viewer:
                    config["inbox_member"] = str(viewer.id)
                try:
                    config["inbox_channels"] = await asyncio.wait_for(inbox_channels(guild, settings, viewer), 12)
                except asyncio.TimeoutError:
                    return reply({"error": "unavailable"}, 503)
                if not still_valid():
                    return reply({"error": "unavailable"}, 503)
            return reply(config)
        if "channel" in request.match_info:
            cid = request.match_info["channel"]
            if not re.fullmatch(r"[1-9][0-9]{14,19}", cid):
                return reply({"error": "not_found"}, 404)
            def find_room():
                return next((c for c in inbox_candidates(guild, settings, viewer) if c.id == int(cid)), None)
            channel = find_room()
            if channel is None or not await check_room(guild, settings, channel, viewer) or not still_valid():
                return reply({"error": "not_found"}, 404)
            async def recent():
                return [post(m) async for m in channel.history(limit=30) if not m.is_system()]
            try:
                posts = await asyncio.wait_for(recent(), timeout=6)
            except (discord.Forbidden, discord.NotFound):
                return reply({"error": "not_found"}, 404)
            except (discord.DiscordException, ClientError, OSError, asyncio.TimeoutError):
                return reply({"error": "unavailable"}, 503)
            if (not still_valid() or find_room() is not channel or
                    not await check_room(guild, settings, channel, viewer) or not still_valid() or find_room() is not channel):
                return reply({"error": "not_found"}, 404)
            payload = {"guild_id": str(guild.id), "channel_id": cid, "name": channel.name, "posts": posts}
            if viewer:
                payload["inbox_member"] = str(viewer.id)
            return reply(payload)
        if "topic" in request.match_info:
            topic = request.match_info["topic"]
            revision = await topics[topic].wait(request.query.get("after"))
            return reply({"revision": revision})
        key = request.match_info["id"]
        if request.match_info["kind"] == "guilds":
            if key == str(gid):
                return reply(server(guild, viewer), topic=topics["guilds"])
        elif re.fullmatch(r"[1-9][0-9]{14,19}", key):
            member = guild.get_member(int(key))
            if member and not member.bot:
                banner = None
                if not member.guild_banner:
                    banner = await client.banners.get(member.id)
                    # Recheck access and snapshot presence after the REST call.
                    if not client.connected or client.get_guild(gid) is not guild or guild.unavailable or not guild.me:
                        return reply({"error": "gateway_or_guild_unavailable"}, 503)
                    member = guild.get_member(int(key))
                    if not member or member.bot:
                        return reply({"error": "not_found"}, 404)
                return reply({"success": True, "data": presence(member, banner)}, topic=topics["users"])
        return reply({"error": "not_found"}, 404)

    if not cloud:
        app.router.add_post("/v1/pair", get)
    else:
        app.router.add_post("/v1/enroll", get)
    app.router.add_get("/health", get)
    app.router.add_get("/v1/servers", get)
    for base in ("/v1", "/v1/servers/{guild}"):
        if cloud:
            app.router.add_post(base + "/member", get)
        app.router.add_get(base + "/inbox/{channel}", get)
        app.router.add_get(base + "/config", get)
        app.router.add_get(base + "/changes/{topic:users|guilds}", get)
        app.router.add_get(base + "/{kind:users|guilds}/{id}", get)
    return app


async def main():
    token = os.environ.get("DISCORD_TOKEN", "").strip()
    if not token:
        raise SystemExit("Missing DISCORD_TOKEN")
    settings = Settings.parse(os.getenv("GUILD_ID", ""), os.getenv("USER_IDS", ""),
                              inbox=os.getenv("INBOX_ENABLED") == "1",
                              channels=os.getenv("INBOX_CHANNEL_IDS", ""),
                              discover=os.getenv("DISCOVER_GUILDS") == "1")
    login = os.environ.get("TAILSCALE_LOGIN", "").strip()
    pairing = Pairing.load()
    if not pairing and not login:
        raise SystemExit("No service credentials. Run cordpeek-setup.")
    intents = discord.Intents(guilds=True, members=True, presences=True, voice_states=True,
                              message_content=settings.inbox)
    async with Gateway(intents=intents, max_messages=None) as client:
        state = os.environ.get("STATE_DIRECTORY")
        if state and settings.inbox and pairing:
            client.links = InboxLinks(Path(state))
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
