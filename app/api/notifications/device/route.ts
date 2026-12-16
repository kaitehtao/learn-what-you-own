import { apiError, getSupabaseAdminClient, requireSupabaseUser } from "../../../supabase-server";
import { pushConfig } from "../../../iphone-config";
import { deviceToken } from "../../../iphone-push";

export const dynamic = "force-dynamic";

export async function GET(request: Request) {
  try {
    await requireSupabaseUser(request);
    return Response.json({ enabled: !!pushConfig() }, { headers: { "cache-control": "private, no-store" } });
  } catch (error) { return apiError(error); }
}

async function register(request: Request, remove: boolean) {
  try {
    const { profile } = await requireSupabaseUser(request);
    if (!remove && !pushConfig()) return Response.json({ error: "Push is unavailable." }, { status: 503 });
    const body = await request.json().catch(() => null) as { token?: unknown } | null;
    const token = deviceToken(body?.token);
    if (!token) return Response.json({ error: "Invalid device." }, { status: 400 });
    const admin = getSupabaseAdminClient();
    const devices = admin.from("iphone_devices");
    const user_id = profile.user_id;
    const now = new Date().toISOString();
    if (!remove) {
      // Renew the same member's registration without suppressing pending alerts.
      const renewed = await admin.from("iphone_devices").update({ registered_at: now })
        .match({ token, user_id }).select("registered_at");
      if (renewed.error) return Response.json({ error: "Device update failed." }, { status: 503 });
      if (renewed.data.length) return Response.json({ updated: true });
    }
    const { error } = remove
      ? await devices.delete().eq("user_id", user_id).eq("token", token)
      : await devices.upsert({ token, user_id, registered_at: now, delivered_through: now, retry_after: now });
    if (error) return Response.json({ error: "Device update failed." }, { status: 503 });
    return Response.json({ updated: true });
  } catch (error) { return apiError(error); }
}
export function POST(request: Request) { return register(request, false); }
export function DELETE(request: Request) { return register(request, true); }
