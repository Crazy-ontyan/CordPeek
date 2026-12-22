#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
test "$(id -u)" = 0
dir=/opt/cordpeek
install -d -m 755 "$dir"
python3 -m venv "$dir/.venv"
"$dir/.venv/bin/pip" install --disable-pip-version-check -q -r requirements.txt
"$dir/.venv/bin/python" -m unittest discover -s . -v
install -m 644 cordpeek.py "$dir/"
install -m 755 invite.py /usr/local/bin/cordpeek-invite
install -m 755 configure.py "$dir/"
ln -sfn "$dir/configure.py" /usr/local/bin/cordpeek-setup
install -m 644 cordpeek.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable cordpeek.service
if test -f /etc/cordpeek.env; then systemctl restart cordpeek.service; fi
