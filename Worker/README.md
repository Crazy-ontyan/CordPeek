# CordPeek over Cloudflare

初回はTailscale経由でペアリングします。iPhoneの **設定 → Botに接続** で今のBotの `.ts.net` アドレスを使い、**Cloudflareを優先 → 接続を確認 → 読み込んで保存** と進めます。キーはアプリとウィジェットの共有キーチェーンに保存されます。サーバー側の初期設定が済んでいれば、次の手順を繰り返す必要はありません。

Use this optional route with a trusted, single-owner [CordPeek Bot](../Bot/README.md). Pair the phone over Tailscale once. The existing server identifier and favorite selections stay on the device. Keep the original Tailscale address in **Settings → Connect Bot** and enable **Prefer Cloudflare**, then test and save. The Worker receives the requests, bearer key and responses over HTTPS. Discord's bot token stays on the guest.

| Listener | Reachable through | Authentication |
| --- | --- | --- |
| 127.0.0.1 port 8787 | Tailscale Serve | Owner identity from Serve. Only this listener supports pairing. |
| 127.0.0.1 port 8788 | A private Workers VPC HTTP service | Bearer key checked by both the Worker and the bot. |

Never route a public hostname or Funnel to port 8787. Never put the key in a URL, widget settings, repository, or support logs. Anyone holding the key can read the configured guild's roster and shared activities. Keep the host, its local processes and the Cloudflare account trusted.

## Server setup

1. Install the current Bot and verify access over Tailscale. Create a dedicated, remotely managed [Cloudflare Tunnel and Workers VPC service](https://developers.cloudflare.com/workers-vpc/get-started/). Use an HTTP service on `127.0.0.1`, port `8788`, with that tunnel as its network. Leave public tunnel hostnames empty. Note the service ID. [Workers VPC pricing](https://developers.cloudflare.com/workers-vpc/platform/pricing/) may change after the beta.
2. Install [cloudflared](https://pkg.cloudflare.com/) on the same Linux guest. From the repository root in a root Bash shell, store the tunnel token and enable its connector. The provided unit expects `/usr/local/bin/cloudflared`.

```bash
install -d -m 700 /etc/cordpeek
umask 077
read -rs -p 'Tunnel token ' token
printf '%s' "$token" > /etc/cordpeek/tunnel-token
unset token
install -m 644 Bot/cordpeek-tunnel.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now cordpeek-tunnel
```

3. Choose a dedicated Worker name on your [workers.dev subdomain](https://developers.cloudflare.com/workers/configuration/routing/workers-dev/). Replace the example origin below. Generate one 256-bit key on the guest. The command prints only its SHA-256 digest.

```bash
python3 - <<'PY'
import hashlib, json, os, secrets
os.umask(0o077)
key = secrets.token_hex(32)
with open('/etc/cordpeek/pairing.json', 'x') as file:
    json.dump({'origin': 'https://cordpeek.example.workers.dev', 'key': key}, file)
print(hashlib.sha256(key.encode()).hexdigest())
PY
install -d -m 755 /etc/systemd/system/cordpeek.service.d
install -m 644 Bot/cloud.conf /etc/systemd/system/cordpeek.service.d/cloud.conf
systemctl daemon-reload
systemctl restart cordpeek
```

4. In the Worker directory on your development machine, create an untracked `wrangler.jsonc`. Substitute your service ID and Worker name.

```json
{
  "name": "cordpeek",
  "main": "worker.mjs",
  "compatibility_date": "2026-07-01",
  "workers_dev": true,
  "preview_urls": false,
  "observability": { "enabled": false },
  "vpc_services": [{ "binding": "BOT", "service_id": "YOUR_SERVICE_ID" }]
}
```

5. Run `node --test test.mjs`, then `npx wrangler deploy`. Set `npx wrangler secret put PAIR_SHA256` to the digest printed above. The Worker denies requests until this secret is present. Check that an unauthenticated request to the Worker’s `/health` returns 401 and that the public `/v1/pair` route returns 404. The owner can now pair in CordPeek.

## Recovery

Network errors, HTTP 429 and server errors trigger a retry over the original Tailscale connection. The app cannot turn on the VPN. To force Tailscale, connect the VPN, disable **Prefer Cloudflare**, test and save. This removes the phone's stored key. To revoke all devices, disable the Worker and stop the tunnel, replace the pairing file with a new key, update the Worker secret, restart the bot and reconnect each phone via Tailscale. Removing the systemd drop-in, reloading systemd and restarting CordPeek restores a Tailscale-only bot.
