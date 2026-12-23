// Only a digest of the random pairing key is stored in Worker secrets.
const encoder = new TextEncoder()
const privateHeaders = {
  "Content-Type": "application/json",
  "Cache-Control": "private, no-store",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
}

const error = (status) => new Response('{"error":"unavailable"}', { status, headers: privateHeaders })

// Validate the operation separately while forwarding the full server-scoped path.
function operation(url) {
  return url.pathname.replace(/^\/v1\/servers\/[1-9][0-9]{14,19}\//, "/v1/")
}

export function permitted(url) {
  const path = operation(url)
  if (url.protocol !== "https:" || url.port || url.username || url.password) return false
  if (/^\/v1\/changes\/(users|guilds)$/.test(path)) {
    return /^\?after=[a-f0-9]{24}$/.test(url.search)
  }
  return !url.search && (url.pathname === "/health" || url.pathname === "/v1/servers" || path === "/v1/config" ||
    /^\/v1\/(guilds|users|inbox)\/[1-9][0-9]{14,19}$/.test(path))
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    const path = operation(url)
    const enroll = request.method === "POST" && url.protocol === "https:" && !url.port &&
      !url.username && !url.password && url.pathname === "/v1/enroll" && !url.search
    const link = request.method === "POST" && url.protocol === "https:" && !url.port &&
      !url.username && !url.password && path === "/v1/member" && !url.search
    if (!enroll && !link && (request.method !== "GET" || !permitted(url))) return error(404)
    const auth = request.headers.get("Authorization") || ""
    if (!/^[a-f0-9]{64}$/.test(env.PAIR_SHA256 || "")) return error(401)
    if (enroll) {
      if (!/^Invite [0-9a-f]{64}$/.test(auth)) return error(401)
    } else {
      if (!/^Bearer [0-9a-f]{64}$/.test(auth)) return error(401)
      const digest = await crypto.subtle.digest("SHA-256", encoder.encode(auth.slice(7)))
      const expected = Uint8Array.from(env.PAIR_SHA256.match(/../g), hex => parseInt(hex, 16))
      if (!crypto.subtle.timingSafeEqual(digest, expected)) return error(401)
    }

    const headersToSend = { Authorization: auth }
    if (link) {
      const code = request.headers.get("X-CordPeek-Code") || ""
      if (!/^[0-9a-f]{32}$/.test(code)) return error(403)
      headersToSend["X-CordPeek-Code"] = code
    } else if (path === "/v1/config" || path.startsWith("/v1/inbox/") || path.startsWith("/v1/guilds/")) {
      const member = request.headers.get("X-CordPeek-Member")
      if (member !== null) {
        if (!/^[1-9][0-9]{14,19}\.[0-9a-f]{64}$/.test(member)) return error(403)
        headersToSend["X-CordPeek-Member"] = member
      }
    }
    // A fixed destination and a fresh request prevent forwarding identity headers.
    const target = "http://127.0.0.1:8788" + url.pathname + url.search
    try {
      const response = await env.BOT.fetch(new Request(target, {
        method: request.method, headers: headersToSend, redirect: "manual",
      }))
      if (![200, 401, 403, 404, 409, 429, 503].includes(response.status) ||
          !response.headers.get("content-type")?.startsWith("application/json")) return error(502)
      const headers = new Headers(privateHeaders)
      const revision = response.headers.get("X-CordPeek-Revision")
      if (/^[a-f0-9]{24}$/.test(revision || "")) headers.set("X-CordPeek-Revision", revision)
      return new Response(response.body, { status: response.status, headers })
    } catch {
      return error(502)
    }
  },
}
