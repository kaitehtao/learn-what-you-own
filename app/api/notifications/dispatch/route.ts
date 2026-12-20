import { env } from "cloudflare:workers";
import { getSupabaseAdminClient } from "../../../supabase-server";
import { alertRequest, providerToken } from "../../../iphone-push";
import { pushConfig } from "../../../iphone-config";

export const dynamic = "force-dynamic";
export async function POST(request: Request) {
  const secret = (env as unknown as Record<string, string>).NOTIFICATION_CRON_SECRET;
  if (!secret || request.headers.get("authorization") !== "Bearer " + secret) return new Response(null, { status: 401 });
  const config = pushConfig();
  if (!config) return new Response(null, { status: 204 });
  try {
    const db = getSupabaseAdminClient();
    const expired = await db.from("iphone_devices").delete().lt("registered_at", new Date(Date.now() - 30 * 86400000).toISOString());
    if (expired.error) throw expired.error;
    const { data, error } = await db.from("pending_iphone_alerts").select("token,user_id,registered_at,latest").order("latest").limit(12);
    if (error) throw error;
    if (!data.length) return Response.json({ sent: 0 });
    const jwt = await providerToken(config);
    let sent = 0;
    const results = await Promise.allSettled(data.map(async row => {
      const match = { token: row.token, user_id: row.user_id, registered_at: row.registered_at };
      const devices = () => db.from("iphone_devices");
      const claim = await devices().update({ retry_after: new Date(Date.now() + 600000).toISOString() })
        .match(match).lte("retry_after", new Date().toISOString()).lt("delivered_through", row.latest).select("registered_at");
      if (claim.error) throw claim.error;
      if (!claim.data.length) return;
      const response = await fetch(alertRequest(row.token, jwt));
      const result = await response.json().catch(() => null) as { reason?: string } | null;
      if (response.ok) {
        const update = await devices().update({ delivered_through: row.latest, retry_after: new Date().toISOString() }).match(match);
        if (update.error) throw update.error;
        sent++;
      } else if (response.status === 410 || result?.reason === "BadDeviceToken") {
        const deleted = await devices().delete().match(match);
        if (deleted.error) throw deleted.error;
      } else throw new Error("Delivery failed");
    }));
    const failed = results.filter(result => result.status === "rejected").length;
    return Response.json({ sent, failed }, { status: failed ? 503 : 200 });
  } catch { return Response.json({ error: "Push delivery unavailable." }, { status: 503 }); }
}
