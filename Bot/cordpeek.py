"""Read-only Discord Gateway bridge. Publish loopback only over a private HTTPS network."""
import asyncio
import logging
import os
import re
from dataclasses import dataclass

import discord
from aiohttp import web


@dataclass(frozen=True)
class Settings:
    guild: int
    users: tuple[int, ...]

    @classmethod
    def parse(cls, guild, users):
        ids = list(dict.fromkeys(users.replace(",", " ").split()))
        if not 1 <= len(ids) <= 4 or any(not re.fullmatch(r"[1-9][0-9]{14,19}", i)
                                        for i in [guild, *ids]):
            raise ValueError("Set GUILD_ID and 1–4 comma-separated USER_IDS (numeric Discord IDs).")
        return cls(int(guild), tuple(map(int, ids)))


def presence(member):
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
    return {
        "discord_user": {"id": str(member.id), "username": member.name,
                         "global_name": member.display_name,
                         "avatar": member.avatar.key if member.avatar else None},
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
        # Return names only for the roster. Detailed presence stays limited to favorites.
        game = next((a.name for a in member.activities if a.type == discord.ActivityType.playing
                     and a.name), None) if member.status != discord.Status.offline else None
        members.append({"id": str(member.id), "bot": member.bot,
                        "username": member.display_name, "status": str(member.status),
                        "avatar_url": str(member.display_avatar.with_size(128).with_format("png")),
                        "channel_id": str(room) if room in channels else None,
                        "game": {"name": game} if game else None})
    members.sort(key=lambda m: (m["bot"], m["status"] == "offline", m["username"].casefold()))
    return {"name": guild.name, "presence_count": online, "partial": not guild.chunked,
            "channels": [{"id": str(i), "name": name} for i, name in channels.items()],
            "members": members}


class Gateway(discord.Client):
    connected = False

    async def on_ready(self):
        self.connected = True
        logging.info("Discord ready")

    async def on_resumed(self):
        self.connected = True

    async def on_disconnect(self):
        self.connected = False


def api(client, settings, login):
    app = web.Application()

    def reply(data, status=200):
        return web.json_response(data, status=status, headers={"Cache-Control": "no-store"})

    async def get(request):
        if request.path != "/health" and (not login or request.headers.get("Tailscale-User-Login") != login):
            return reply({"error": "access_denied"}, 403)
        guild = client.get_guild(settings.guild)
        if not client.connected or not guild or guild.unavailable or not guild.me:
            return reply({"error": "gateway_or_guild_unavailable"}, 503)
        if request.path == "/health":
            return reply({"ready": True})
        if request.path == "/v1/config":
            valid = [str(i) for i in settings.users if (m := guild.get_member(i)) and not m.bot]
            if len(valid) != len(settings.users):
                return reply({"error": "check_guild_members"}, 409)
            return reply({"guild_id": str(settings.guild), "user_ids": valid, "name": guild.name})
        key = request.match_info["id"]
        if request.match_info["kind"] == "guilds":
            if key == str(settings.guild):
                return reply(server(guild))
        elif key in map(str, settings.users):
            member = guild.get_member(int(key))
            if member and not member.bot:
                return reply({"success": True, "data": presence(member)})
        return reply({"error": "not_found"}, 404)

    app.router.add_get("/health", get)
    app.router.add_get("/v1/config", get)
    app.router.add_get("/v1/{kind:users|guilds}/{id}", get)
    return app


async def main():
    token = os.environ.get("DISCORD_TOKEN", "").strip()
    if not token:
        raise SystemExit("Missing DISCORD_TOKEN")
    settings = Settings.parse(os.getenv("GUILD_ID", ""), os.getenv("USER_IDS", ""))
    login = os.environ.get("TAILSCALE_LOGIN", "").strip()
    if not login:
        raise SystemExit("Missing TAILSCALE_LOGIN")
    intents = discord.Intents(guilds=True, members=True, presences=True, voice_states=True)
    async with Gateway(intents=intents, max_messages=None) as client:
        runner = web.AppRunner(api(client, settings, login), access_log=None)
        await runner.setup()
        try:
            await web.TCPSite(runner, "127.0.0.1", 8787).start()
            await client.start(token)
        finally:
            await runner.cleanup()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    try:
        asyncio.run(main())
    except discord.LoginFailure:
        raise SystemExit("Bot login failed. Check DISCORD_TOKEN.") from None
    except discord.PrivilegedIntentsRequired:
        raise SystemExit("Enable Presence Intent and Server Members Intent on the Bot page.") from None
    except KeyboardInterrupt:
        pass
