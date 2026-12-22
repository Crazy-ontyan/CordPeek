#!/usr/bin/env python3
"""Issue one single-use, ten-minute URL in an administrator terminal."""
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import time

if os.geteuid() or not os.isatty(1):
    raise SystemExit("Use a private root terminal.")
origin = json.loads(Path("/etc/cordpeek/pairing.json").read_text())["origin"]
if not re.fullmatch(r"https://[a-z0-9.-]+", origin):
    raise SystemExit("Check the service origin.")
root = Path("/run/cordpeek")
stat = root.stat()
code = secrets.token_hex(32)
path = root / secrets.token_hex(16)
with path.open("x") as file:
    os.fchmod(file.fileno(), 0o600)
    file.write(f"{int(time.time()) + 600} {hashlib.sha256(code.encode()).hexdigest()}")
os.chown(path, stat.st_uid, stat.st_gid)
path.replace(root / "invite")
print(origin + "/#invite=" + code)
