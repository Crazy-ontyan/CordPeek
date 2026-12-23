#!/opt/cordpeek/.venv/bin/python
"""Interactive setup. Run inside the guest with a private terminal."""
import getpass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import secrets
import tempfile
import time
from urllib.error import URLError, HTTPError
from urllib.request import urlopen

from cordpeek import Settings, valid_origin


def main():
    if os.geteuid() != 0 or not sys.stdin.isatty():
        raise SystemExit("Run cordpeek-setup as root in an interactive guest shell.")
    origin = input("Public HTTPS origin (e.g. https://bot.example.org): ").strip().lower().rstrip("/")
    if not valid_origin(origin):
        raise SystemExit("Use a dedicated HTTPS hostname without path, port or credentials.")
    inbox = input("Enable channel inbox? Requires Message Content Intent [y/N]: ").lower().strip() == "y"
    channels = input("Allowed channel IDs, comma-separated (blank for all eligible channels): ").strip() if inbox else ""
    guild = input("Primary Discord server ID: ").strip()
    discover = input("Share all joined servers with every paired device? [y/N]: ").strip().lower() == "y"
    try:
        settings = Settings.parse(guild, inbox=inbox, channels=channels)
    except ValueError as error:
        raise SystemExit(str(error)) from None
    token = getpass.getpass("Discord BOT token (hidden): ").strip()
    if not re.fullmatch(r"[A-Za-z0-9._-]{30,256}", token):
        raise SystemExit("Check the bot token.")
    directory = Path("/etc/cordpeek")
    directory.mkdir(mode=0o700, exist_ok=True)
    pairing = directory / "pairing.json"
    if pairing.exists():
        if json.loads(pairing.read_text())["origin"] != origin:
            raise SystemExit("An existing registration uses another origin. Back it up and rotate it before switching.")
    else:
        with pairing.open("x", opener=lambda p, flags: os.open(p, flags, 0o600)) as file:
            json.dump({"origin": origin, "key": secrets.token_hex(32)}, file)
    override = Path("/etc/systemd/system/cordpeek.service.d")
    override.mkdir(exist_ok=True)
    (override / "registration.conf").write_text("[Service]\nLoadCredential=cordpeek-pairing:/etc/cordpeek/pairing.json\n")
    path = Path("/etc/cordpeek.env")
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        file.write(f"DISCORD_TOKEN={token}\nGUILD_ID={settings.guild}\n")
        file.write(f"DISCOVER_GUILDS={int(discover)}\n")
        file.write(f"INBOX_ENABLED={int(inbox)}\nINBOX_CHANNEL_IDS={','.join(map(str,settings.channels))}\n")
    os.replace(file.name, path)
    subprocess.run(["systemctl", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "restart", "cordpeek"], check=True)
    for _ in range(45):
        time.sleep(1)
        try:
            with urlopen("http://127.0.0.1:8787/health", timeout=2) as response:
                if response.status == 200:
                    print("Discord connected.")
                    print("Route HTTPS to loopback port 8788, then run cordpeek-invite.")
                    return
        except (HTTPError, URLError, TimeoutError):
            pass
    raise SystemExit("Check the token, guild, invite and intents. See journalctl -u cordpeek -n 20.")


if __name__ == "__main__":
    main()
