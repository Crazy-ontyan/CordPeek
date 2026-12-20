#!/opt/cordpeek/.venv/bin/python
"""Interactive setup. Run inside the guest with a private terminal."""
import getpass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib.error import URLError, HTTPError
from urllib.request import urlopen

from cordpeek import Settings


def main():
    if os.geteuid() != 0 or not sys.stdin.isatty():
        raise SystemExit("Run cordpeek-setup as root in an interactive guest shell.")
    info = json.loads(subprocess.check_output(["tailscale", "status", "--json"]))
    if info["BackendState"] != "Running":
        raise SystemExit("First sign in with tailscale up --accept-dns=false --accept-routes=false")
    owner = info["User"].get(str(info["Self"]["UserID"]), {}).get("LoginName")
    if not owner or not re.fullmatch(r"[\w.@+-]+", owner) or info["Self"].get("Tags"):
        raise SystemExit("Use an untagged Tailscale node signed in with your iPhone account.")
    print("Only the Tailscale account that owns this node will have access.")
    guild = input("Discord server ID: ").strip()
    users = input("Discord user IDs (1-4, comma-separated): ").strip()
    try:
        settings = Settings.parse(guild, users)
    except ValueError as error:
        raise SystemExit(str(error)) from None
    token = getpass.getpass("Discord BOT token (hidden): ").strip()
    if not re.fullmatch(r"[A-Za-z0-9._-]{30,256}", token):
        raise SystemExit("Check the bot token.")
    path = Path("/etc/cordpeek.env")
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        file.write(f"DISCORD_TOKEN={token}\nGUILD_ID={settings.guild}\n")
        file.write("USER_IDS=" + ",".join(map(str, settings.users)) + "\n")
        file.write(f"TAILSCALE_LOGIN={owner}\n")
    os.replace(file.name, path)
    subprocess.run(["systemctl", "restart", "cordpeek"], check=True)
    for _ in range(45):
        time.sleep(1)
        try:
            with urlopen("http://127.0.0.1:8787/health", timeout=2) as response:
                if response.status == 200:
                    print("Discord connected.")
                    print("CordPeek URL: https://" + info["Self"]["DNSName"].rstrip("."))
                    return
        except (HTTPError, URLError, TimeoutError):
            pass
    raise SystemExit("Check the token, guild, invite and intents. See journalctl -u cordpeek -n 20.")


if __name__ == "__main__":
    main()
