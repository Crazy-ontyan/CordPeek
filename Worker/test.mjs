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
    "/v1/users/123456789012345678", "/v1/changes/users?after=" + revision]) {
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
