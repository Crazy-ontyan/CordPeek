# Optional HTTPS gateway

CordPeek accepts an HTTPS registration URL. A dedicated reverse proxy is sufficient for the [bot setup](../Bot/README.md). This directory contains an optional request filter for operators using a compatible serverless runtime.

## Contract

- Bind a private HTTP service named `BOT` to the authenticated listener on port 8788. Never expose the internal listener directly to the internet.
- Set `PAIR_SHA256` through the deployment platform’s secret store to the lowercase SHA-256 digest of the 64-character service key. Keep the original key on the bot host. Rotate both together.
- Use a dedicated HTTPS origin. Disable request body, header and response logging, including personal link codes and keys. Do not cache responses. Apply rate limits to registration attempts.
- The gateway accepts authenticated GET requests for configuration, presence, server data, changes and inbox channels. It forwards POST requests to `/v1/enroll` only with a well-formed invitation header. The bot verifies the single-use code and expiry.
- A paired device sends a one-time `X-CordPeek-Code` to `POST /v1/member`. Forward `X-CordPeek-Member` only on authenticated GET requests for `/v1/config`, `/v1/guilds/{id}` and `/v1/inbox/{id}`. The bot checks both the device credential and the member’s current channel permissions.
- For discovery, allow authenticated `GET /v1/servers`. For additional servers, replace the `/v1` prefix with `/v1/servers/{guild_id}` for config, users, guilds, changes, inbox and member verification. Preserve this prefix when forwarding requests. Enrollment remains at the original root.
- The app never requires a Discord bot token. Users enter only their registration URL in **Settings → Add Server**.

Run `node --test Worker/test.mjs` with a current Node.js release. Before enrolling a device, confirm that anonymous data requests are rejected, redirects are blocked, and invitations cannot be replayed.
