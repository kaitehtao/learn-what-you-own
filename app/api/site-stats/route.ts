import { publicStatsReader } from "../../data/publicStatsReader";
import { env } from "cloudflare:workers";
import { featuredDossiers } from "../../data/featuredDossiers";

export const dynamic = "force-dynamic";

async function loadStats() {
  const runtimeEnv = env as typeof env & { RELEASE_COMMIT_SHA?: string };
  const [catalog, dossiers, sourceCounts, claims] = await Promise.all([
    env.DB.prepare(`SELECT COUNT(*) AS total,
      SUM(CASE WHEN listing_scope='listed' THEN 1 ELSE 0 END) AS listed,
      SUM(CASE WHEN listing_scope='otc' THEN 1 ELSE 0 END) AS otc
      FROM companies WHERE is_active=1`).first<{ total: number; listed: number; otc: number }>(),
    env.DB.prepare("SELECT COUNT(*) AS count FROM company_dossiers WHERE status='published'").first<{ count: number }>(),
    env.DB.prepare("SELECT total, by_ticker, refreshed_at FROM site_source_counts WHERE id = 1").first<{ total: number; by_ticker: string; refreshed_at: string }>(),
    env.DB.prepare(`SELECT COUNT(*) AS total,
      SUM(CASE WHEN source_url LIKE 'https://%' THEN 1 ELSE 0 END) AS sourced
      FROM dossier_claims WHERE status='published'`).first<{ total: number; sourced: number }>(),
  ]);

  const publishedClaims = Number(claims?.total ?? 0);
  const sourcedClaims = Number(claims?.sourced ?? 0);
  if (!sourceCounts) return Response.json({ error: "Source counts pending" }, { status: 503 });
  const sourceCountsByTicker: Record<string, number> = JSON.parse(sourceCounts.by_ticker);
  for (const [ticker, dossier] of Object.entries(featuredDossiers)) {
    sourceCountsByTicker[ticker] = Math.max(sourceCountsByTicker[ticker] ?? 0, new Set(dossier.sources.map((source) => source.href)).size);
  }
  const payload = {
    researchableSymbols: Number(catalog?.total ?? 0),
    listedSymbols: Number(catalog?.listed ?? 0),
    otcSymbols: Number(catalog?.otc ?? 0),
    publishedDossiers: Number(dossiers?.count ?? 0),
    uniquePrimarySources: Number(sourceCounts.total),
    sourcesRefreshedAt: sourceCounts.refreshed_at,
    publishedClaims,
    sourcedClaims,
    claimSourceCoverage: publishedClaims ? Math.round((sourcedClaims / publishedClaims) * 100) : 0,
    sourceCountsByTicker,
    definitions: {
      researchableSymbols: "Distinct active NYSE, Nasdaq, and OTC symbols in the authoritative D1 companies table.",
      uniquePrimarySources: "Distinct HTTPS evidence documents, with SEC URLs deduplicated by filing accession.",
    },
    releaseCommit: runtimeEnv.RELEASE_COMMIT_SHA ?? "unavailable",
    checkedAt: new Date().toISOString(),
  };
  return Response.json(payload, { headers: { "cache-control": "no-store, max-age=0" } });
}

const readStats = publicStatsReader(loadStats);

export async function GET(request: Request) {
  return readStats(request);
}
