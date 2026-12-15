import vinext from "vinext";
import { defineConfig } from "vite";
import hostingConfig from "./.openai/hosting.json" with { type: "json" };
import { sites } from "./build/sites-vite-plugin.ts";

// The legacy Workers Builds connection ran wrangler deploy on feature branches.
// GitHub Actions is the only automatic production publisher.
if (process.env.WORKERS_CI_BRANCH || process.env.WORKERS_CI_COMMIT_SHA) {
  throw new Error("Workers Builds disabled for this repository. Use GitHub Actions on main.");
}

const SITE_CREATOR_PLACEHOLDER_DATABASE_ID =
  "8c2f7a1b-aa6e-45be-8e89-8c64bb0be557";
const DOSSIER_INGESTION_QUEUE = "lwyo-dossier-ingestion";
const DOSSIER_INGESTION_DEAD_LETTER_QUEUE = "lwyo-dossier-ingestion-dlq";

const { d1, r2 } = hostingConfig;

// macOS Seatbelt blocks FSEvents, so Codex previews need polling for HMR.
const isCodexSeatbeltSandbox = process.env.CODEX_SANDBOX === "seatbelt";

const localBindingConfig = {
  main: "./worker/index.ts",
  compatibility_flags: ["nodejs_compat"],
  // SEC filing extraction and evidence validation need materially more than
  // the former 100 ms ceiling. Keep a firm bound while allowing the paid
  // Worker enough CPU to finish one audited dossier job.
  limits: { cpu_ms: 30_000 },
  // Preserve a direct fallback URL for smoke tests and incident recovery.
  workers_dev: true,
  // Supabase's public runtime values are managed in the Cloudflare dashboard.
  // Preserve them when the Git integration runs `wrangler deploy`.
  keep_vars: true,
  // Keep the canonical public origin attached to this Worker. Without an
  // explicit route, a successful workers.dev deploy can leave the apex domain
  // serving an older Sites deployment.
  routes: [
    // Zone routes preserve the existing proxied DNS records. A custom-domain
    // attachment would try to replace them and can leave the public apex on a
    // stale Sites deployment after the Worker code has already uploaded.
    { pattern: "learnwhatyouown.com/*", zone_name: "learnwhatyouown.com" },
    { pattern: "www.learnwhatyouown.com/*", zone_name: "learnwhatyouown.com" },
  ],
  // Rotate filing facts through the dossier universe in small five-minute
  // batches. This keeps each invocation bounded while completing a full
  // historical-valuation refresh cycle in roughly three days.
  // 15:00 UTC is 08:00 PDT and 16:00 UTC is 08:00 PST; the Worker confirms
  // local time before member alerts and the digest are delivered.
  triggers: { crons: ["0-59/5 * * * *", "1-59/5 * * * *", "2-59/5 * * * *", "3-59/5 * * * *", "4-59/5 * * * *", "*/15 * * * *", "0 0,6,12,18 * * *", "0 15,16 * * *"] },
  queues: {
    producers: [
      { binding: "DOSSIER_INGESTION_QUEUE", queue: DOSSIER_INGESTION_QUEUE },
    ],
    consumers: [
      {
        queue: DOSSIER_INGESTION_QUEUE,
        max_batch_size: 1,
        max_batch_timeout: 5,
        max_retries: 5,
        retry_delay: 30,
        max_concurrency: 2,
        dead_letter_queue: DOSSIER_INGESTION_DEAD_LETTER_QUEUE,
      },
    ],
  },
  // Source-grounded owner narratives are produced in bounded, auditable jobs.
  // Deterministic citation and completeness checks still control promotion.
  ai: { binding: "AI" },
  d1_databases: d1
    ? [
        {
          binding: d1,
          database_name: "site-creator-d1",
          database_id: SITE_CREATOR_PLACEHOLDER_DATABASE_ID,
        },
      ]
    : [],
  r2_buckets: r2
    ? [
        {
          binding: r2,
          bucket_name: "site-creator-r2",
        },
      ]
    : [],
};

export default defineConfig(async () => {
  // Keep Wrangler and Miniflare state project-local. These are non-secret tool
  // settings; application environment belongs in ignored `.env*` files.
  process.env.WRANGLER_WRITE_LOGS ??= "false";
  process.env.WRANGLER_LOG_PATH ??= ".wrangler/logs";
  process.env.MINIFLARE_REGISTRY_PATH ??= ".wrangler/registry";

  // Wrangler snapshots its log path while the Cloudflare plugin is imported.
  const { cloudflare } = await import("@cloudflare/vite-plugin");

  return {
    server: isCodexSeatbeltSandbox
      ? { watch: { useFsEvents: false, usePolling: true } }
      : undefined,
    plugins: [
      vinext(),
      sites(),
      cloudflare({
        viteEnvironment: { name: "rsc", childEnvironments: ["ssr"] },
        config: localBindingConfig,
      }),
    ],
  };
});
