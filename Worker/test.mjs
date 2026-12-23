import test from "node:test"
import assert from "node:assert/strict"
import { createHash, timingSafeEqual } from "node:crypto"
import worker from "./worker.mjs"

crypto.subtle.timingSafeEqual ??= timingSafeEqual
const key = "a".repeat(64)
const revision = "b".repeat(24)
const request = (path, auth = "Bearer " + key) => new Request("https://example.org" + path, {
  headers: { Authorization: auth, Cookie: "ignored", "Tailscale-User-Login": "ignored" }
})
const env = { PAIR_SHA256: createHash("sha256").update(key).digest("hex") }

test("Reject unpaired requests and private or unrelated routes before the tunnel", async () => {
  for (const path of ["/v1/pair", "/v1/config?key=x", "/v1/changes/users", "/v1/users/123", "/admin"]) {
    assert.equal((await worker.fetch(request(path), env)).status, 404)
  }
  for (const auth of ["", "Bearer " + "c".repeat(64)]) {
    assert.equal((await worker.fetch(request("/v1/config", auth), env)).status, 401)
  }
  assert.equal((await worker.fetch(request("/health"), {})).status, 401)
})

test("Forward only allowed paths, a bearer key and a validated revision", async () => {
  for (const path of ["/health", "/v1/config", "/v1/guilds/123456789012345678",
    "/v1/users/123456789012345678", "/v1/inbox/123456789012345678", "/v1/changes/users?after=" + revision]) {
    const BOT = { fetch(req) {
      assert.equal(req.url, "http://127.0.0.1:8788" + path)
      assert.deepEqual([...req.headers.keys()], ["authorization"])
      assert.equal(req.redirect, "manual")
      return Response.json({}, { headers: { "X-CordPeek-Revision": revision, "Set-Cookie": "ignored" } })
    } }
    const response = await worker.fetch(request(path), { ...env, BOT })
    assert.equal(response.status, 200)
    assert.equal(response.headers.get("X-CordPeek-Revision"), revision)
    assert.equal(response.headers.has("Set-Cookie"), false)
    assert.match(response.headers.get("Cache-Control"), /no-store/)
  }
})

test("Only POST with an invitation reaches the registration verifier", async () => {
  const url = "https://example.org/v1/enroll"
  const send = (auth) => new Request(url, {method: "POST", headers: {Authorization: auth}})
  assert.equal((await worker.fetch(request("/v1/enroll"), env)).status, 404)
  assert.equal((await worker.fetch(send("Bearer " + key), env)).status, 401)
  assert.equal((await worker.fetch(request("/v1/inbox/123456789012345678", "Invite " + key), env)).status, 401)
  let forwarded = false
  const BOT = { fetch(req) {
    forwarded = req.method === "POST" && req.headers.get("Authorization") === "Invite " + key
    return Response.json({}, { status: 401 })
  } }
  assert.equal((await worker.fetch(send("Invite " + key), { ...env, BOT })).status, 401)
  assert.ok(forwarded)
})

test("Link only paired devices and limit member headers to inbox routes", async () => {
  const id = "123456789012345678"
  const code = "b".repeat(32)
  const member = id + "." + "c".repeat(64)
  const send = async (path, method, auth, value, token) => {
    const req = new Request("https://example.org" + path, { method, headers: {
      Authorization: auth, "X-CordPeek-Code": value, "X-CordPeek-Member": token
    }})
    const BOT = { fetch(r) {
      assert.equal(r.method, method)
      assert.equal(r.headers.get("X-CordPeek-Code"), path === "/v1/member" ? code : null)
      assert.equal(r.headers.get("X-CordPeek-Member"), path === "/v1/config" || path.includes("/inbox/") || path.includes("/guilds/") ? member : null)
      return Response.json({})
    }}
    return (await worker.fetch(req, { ...env, BOT })).status
  }
  const auth = "Bearer " + key
  assert.equal(await send("/v1/member", "POST", "", code, member), 401)
  assert.equal(await send("/v1/member", "GET", auth, code, member), 404)
  assert.equal(await send("/v1/member", "POST", auth, "bad", member), 403)
  assert.equal(await send("/v1/member", "POST", auth, code, member), 200)
  assert.equal(await send("/v1/config", "GET", auth, code, id), 403)
  for (const path of ["/v1/config", "/v1/inbox/" + id, "/v1/guilds/" + id, "/v1/users/" + id, "/health"]) {
    assert.equal(await send(path, "GET", auth, code, member), 200)
  }
})

test("Keep server-scoped requests isolated and reject unknown operations", async () => {
  const root = "/v1/servers/123456789012345678"
  const token = "123456789012345678." + key
  for (const path of ["/v1/servers", root + "/config", root + "/guilds/123456789012345678",
    root + "/users/123456789012345678", root + "/inbox/123456789012345678",
    root + "/changes/users?after=" + revision, root + "/member"]) {
    const link = path.endsWith("/member")
    const req = new Request("https://example.org" + path, { method: link ? "POST" : "GET",
      headers: { Authorization: "Bearer " + key, "X-CordPeek-Member": token, "X-CordPeek-Code": key.slice(0,32) } })
    const BOT = { fetch(sent) {
      assert.equal(sent.url, "http://127.0.0.1:8788" + path)
      assert.equal(sent.headers.has("X-CordPeek-Member"), /\/(config|guilds|inbox)(\/|$)/.test(path))
      assert.equal(sent.headers.has("X-CordPeek-Code"), link)
      return Response.json({})
    } }
    assert.equal((await worker.fetch(req, { ...env, BOT })).status, 200)
  }
  for (const path of [root + "/pair", root + "/servers", root + "/config?x=1", "/v1/servers/0/config"]) {
    assert.equal((await worker.fetch(request(path), env)).status, 404)
  }
})
