// Retain only completed public JSON within this Worker isolate. Never share
// pending I/O between requests or use the fallback for release verification.
export function publicStatsReader(
  load: () => Promise<Response>,
  wait = (ms: number) => new Promise<void>(resolve => setTimeout(resolve, ms)),
  now = Date.now,
) {
  let previous: { body: string; savedAt: number } | undefined;
  return async (request: Request) => {
    const fresh = request.headers.get("cache-control")?.includes("no-cache")
      || new URL(request.url).searchParams.has("authority-check");
    const delays = [500, 2000, 5000];
    for (let attempt = 0; ; attempt++) {
      try {
        const response = await load();
        if (response.ok) previous = { body: await response.clone().text(), savedAt: now() };
        return response;
      } catch (error) {
        if (!/overload|too many resources|temporar|timeout|timed out|D1_ERROR: internal error/i.test(String(error))) throw error;
        if (!fresh && previous && now() - previous.savedAt < 300_000) {
          return new Response(previous.body, { headers: {
            "content-type": "application/json", "cache-control": "no-store", "x-stats-fallback": "1",
          } });
        }
        if (attempt >= delays.length) {
          console.error("Stats database unavailable after retries");
          return Response.json({ error: "Statistics temporarily unavailable" }, {
            status: 503, headers: { "retry-after": "10", "cache-control": "no-store" },
          });
        }
        await wait(delays[attempt]);
      }
    }
  };
}
