import { env } from "cloudflare:workers";

export function pushConfig() {
  const config = env as unknown as Record<string, string>;
  const { APNS_PRIVATE_KEY: key, APNS_KEY_ID: keyId, APNS_TEAM_ID: team } = config;
  return config.APNS_ENABLED === "1" && key && keyId && team ? { key, keyId, team } : null;
}
