import { test } from "node:test";
import assert from "node:assert/strict";
import { alertRequest, deviceToken, providerToken } from "../app/iphone-push";

test("iPhone pushes reject malformed addresses and contain no member data", async () => {
  const token = "ab".repeat(32);
  assert.equal(deviceToken(token), token);
  for (const bad of [null, 42, token + "/", "f".repeat(65), "a".repeat(300)]) assert.equal(deviceToken(bad), null);
  const request = alertRequest(token, "mock");
  assert.equal(request.url, "https://api.push.apple.com/3/device/" + token);
  assert.equal(request.headers.get("apns-topic"), "com.learnwhatyouown.iphone");
  assert.deepEqual(await request.json(), { aps: { alert: "Open LearnWhatYouOwn to see your notifications.", sound: "default" } });
});

test("Apple provider authorization signs the issuer and timestamp with ES256", async () => {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const key = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64");
  const jwt = await providerToken({ key, keyId: "TEST", team: "TEAM" });
  const [header, payload, signature] = jwt.split(".");
  assert.deepEqual(JSON.parse(Buffer.from(header, "base64url").toString()), { alg: "ES256", kid: "TEST" });
  assert.equal(JSON.parse(Buffer.from(payload, "base64url").toString()).iss, "TEAM");
  assert.ok(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pair.publicKey,
    new Uint8Array(Buffer.from(signature, "base64url")), new TextEncoder().encode(header + "." + payload)));
});
