# LearnWhatYouOwn agent instructions

## Start here

Start in the checkout of `kaitehtao/learn-what-you-own` on this machine. GitHub `origin/main` is authoritative across computers and sessions.

1. Check `git remote get-url origin`, `git status -sb`, and `git fetch origin`. Confirm the repository before syncing. If offline, report that freshness is unknown.
2. On clean main, run `git pull --ff-only origin main`. If dirty, diverged or on a task branch, preserve edits and compare with `git log --oneline --left-right HEAD...origin/main`. Never reset, force push, silently stash, or merge unrelated branches to sync.
3. Use a separate branch or worktree per concurrent task. Check the latest main again before integrating. When authorized to share work, push the branch and open a pull request. Include checks, remaining work, and migration requirements for other sessions. Unpushed edits and chat history are local.
4. Require a passing GitHub verify job before merging a pull request. For a release, watch Cloudflare Workers Builds and the GitHub Actions verification for the merged SHA. Keep production builds on main only. Verify production with `node scripts/verify-authority-parity.mjs --expected-commit "$(git rev-parse origin/main)"` after fetching. Report any mismatch. Avoid a second manual deploy while CI is active.

Before substantive work, read:

- `docs/CANONICAL_PROJECT_STATE.md`
- `PRODUCT.md`
- `docs/ARCHITECTURE.md`
- `DATA_MODEL.md`
- `EDITORIAL_STANDARDS.md`
- `docs/DEPLOYMENT.md`

Historical chats are context, not a source of truth for current code or deployment state.

## Product rules

- Prefer structured claims, evidence, theses, and versioned dossier sections over generic articles or posts.
- Every material factual claim should support a real citation.
- Distinguish verified facts, management statements, estimates, contributor opinions, and AI inference.
- Keep private research and member data private by default.
- Require moderation before community submissions alter published dossiers.
- Do not hard-code prices, market capitalizations, earnings dates, index membership, or ownership data as permanent truth.
- Do not invent financial figures, quotations, customers, suppliers, guidance, sources, or citations.

## Engineering rules

- Work from the existing architecture; avoid unrelated refactors.
- Use strict TypeScript, accessible reusable components, server-side secret handling, and database-enforced authorization/RLS.
- Preserve user work and untracked files unless their disposition is explicitly verified.
- Files under `scripts/production-data/applied-a-ticker-rollout/` are historical applied snapshots, not replayable migrations.
- Add tests for material behavior and run build, lint, type checks, and relevant tests before completion.
- Never commit API keys, service-role keys, database passwords, tokens, or private member data.

## Release rules

GitHub `main` is the authoritative code history. Cloudflare is the canonical public runtime, Supabase is the account/private-data authority, and ChatGPT Sites is a secondary mirror.

Verify every layer independently before saying they are synchronized. A clean Git working tree, a successful local build, a Sites version, or repository documentation is not production proof.

Production data changes require an exact target check, backup, deliberate migration, post-write counts, duplicate/completeness audits, and a release record. Do not replay production snapshots or apply untracked SQL merely because filenames resemble migrations.
