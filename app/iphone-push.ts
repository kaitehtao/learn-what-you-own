export type PushConfig = { key: string; keyId: string; team: string };
export function deviceToken(input: unknown) {
  return typeof input === "string" && /^[a-f0-9]{64,256}$/.test(input) && input.length % 2 === 0 ? input : null;
}

function base64url(data: Uint8Array) {
  return btoa(String.fromCharCode(...data)).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}
const encoder = new TextEncoder();
function part(value: object) { return base64url(encoder.encode(JSON.stringify(value))); }

let cached: { issuer: string; expires: number; jwt: string } | undefined;
export async function providerToken(config: PushConfig) {
  const now = Math.floor(Date.now() / 1000);
  const issuer = config.keyId + "." + config.team;
  if (cached?.issuer === issuer && cached.expires > now) return cached.jwt;
  const pem = config.key.replace(/-----[^-]+-----|\s/g, "");
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), c => c.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const data = part({ alg: "ES256", kid: config.keyId }) + "." + part({ iss: config.team, iat: now });
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, encoder.encode(data));
  const jwt = data + "." + base64url(new Uint8Array(signature));
  cached = { issuer, expires: now + 2700, jwt };
  return jwt;
}

export function alertRequest(token: string, jwt: string) {
  if (!deviceToken(token)) throw new Error("Invalid device");
  return new Request("https://api.push.apple.com/3/device/" + token, {
    method: "POST", redirect: "error",
    headers: {
      authorization: "bearer " + jwt, "apns-topic": "com.learnwhatyouown.iphone",
      "apns-push-type": "alert", "apns-expiration": "0", "apns-collapse-id": "member-inbox",
      "content-type": "application/json",
    },
    body: JSON.stringify({ aps: { alert: "Open LearnWhatYouOwn to see your notifications.", sound: "default" } }),
    signal: AbortSignal.timeout(10000),
  });
}
