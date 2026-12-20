# ADR 0002 — Move hosting from Vercel to Cloudflare Workers

- **Status:** Proposed, 2026-12-20. Becomes Accepted when the PO merges it. Replaces the hosting part of ADR 0001
  (Supabase and sign-in decisions stand).
- **Deciders:** Olugbenga George (PO / Business Owner)

## Context

The PO asked to move Konnector CRM from Vercel to Cloudflare, like konnectortech.com (moved to Cloudflare Pages in
Oct 2026). Reasons:

- **One platform.** DNS for konnectortech.com is already on Cloudflare, and the website's contact form posts website
  inquiries to this CRM (`docs/WEBSITE.md`). One account, one bill, one place to manage domains and secrets.
- **Crons without the per-seat plan.** Vercel Hobby runs jobs only once a day and doesn't allow commercial use
  (ADR 0001 amendment). Vercel Pro is billed per seat. Cloudflare Workers Paid is $5 a month per account and runs
  Cron Triggers every minute if needed.

What the app needs from a host is unchanged (ADR 0001): Next.js App Router with server actions, route handlers and
middleware; the three scheduled jobs; secrets per environment; a preview per pull request; a US East region next to
Supabase; searchable logs.

## Options

### 1. OpenNext adapter on Cloudflare Workers (recommended)

[`@opennextjs/cloudflare`](https://opennext.js.org/cloudflare) takes the output of the real `next build` and runs it on
Workers with Node.js compatibility.

- **Pros:** runs the same Next.js build we test today, so behaviour doesn't drift. Supports everything we use: App
  Router, server actions, route handlers, streaming, middleware (ours is edge middleware). Mature and maintained.
- **Cons:** Cloudflare now points new apps to vinext (option 2) and calls OpenNext the path for apps that can't move
  yet. Node.js middleware (Next 15.2+) isn't supported, so `src/middleware.ts` must stay edge-compatible (it is).
  OpenNext pins a minimum Next.js patch (`>= 15.5.31`), so Next upgrades wait for adapter support.

### 2. vinext on Cloudflare Workers

Cloudflare's recommended path since late 2026: a Vite plugin that re-implements the Next.js API.

- **Pros:** Cloudflare's default; `vinext check` rates the CRM **95% compatible** (the only flag is `__dirname` in
  `eslint.config.mjs`, which isn't app code).
- **Cons:** **beta**, and a re-implementation of Next.js rather than Next.js itself. Moving a production app with RLS,
  role guards and a nonce-based CSP onto a beta framework adds risk for no user-visible gain. Needs `"type": "module"`
  and a second build pipeline.
- Revisit when vinext is generally available; the Worker entry, crons and deploy workflow here carry over.

### 3. Stay on Vercel and upgrade to Pro

- Keeps everything as is. Costs per seat, and keeps the CRM on a different platform from the website.

## Evidence (2026-12-20, branch `claude/bold-archimedes-hh2snw`)

- `pnpm cf:build` succeeds. The Worker is **14.2 MiB, 3.1 MiB gzipped**, well inside the 64 MiB Worker size limit.
- The full Playwright suite ran against the Worker in workerd (Cloudflare's runtime) locally: **60 passed, 1 skipped**
  (the designed mobile skip for a keyboard shortcut). That covers sign-in, role guards, server actions, CSV import,
  PDFs, the CSP and security headers, the REST API, webhooks, cron auth and the Konnect Hub handoff.
- All three Cron Triggers fire through the Worker's `scheduled` handler and log `cron.<job>.completed`; an unknown
  schedule logs `cron.unknown_schedule`.
- **CPU time per request** (warm Worker, demo data, measured from the workerd process on a 2.3 GHz Xeon, median of 7):
  `/login` 22 ms, home 38 ms, `/accounts` 37 ms, `/opportunities` 42 ms, an opportunity 34 ms, `/settings` 53 ms,
  `/api/health` 9 ms, each cron job 10–11 ms. Cloudflare's servers may be faster, but not 4–5× faster, so most pages
  would fail on the Free plan's 10 ms limit (Error 1102).

## Cloudflare plan: Workers Paid is required

| Limit                   | Free          | Paid ($5/month, account)   | Why it matters here                        |
| ----------------------- | ------------- | -------------------------- | ------------------------------------------ |
| CPU time per request    | 10 ms         | 30 s default (up to 5 min) | CRM pages measured 22–53 ms (see Evidence) |
| Subrequests per request | 50            | 10,000                     | A dashboard makes many Supabase calls      |
| Cron Triggers (account) | 5             | 1,000                      | Staging + production need 6                |
| Requests                | 100,000 a day | 10 million a month incl.   | Comfortable either way at our volume       |

Waiting on Supabase doesn't count as CPU time, so typical CRM use stays inside the included 30 million CPU-ms a month.

## What changes

| Vercel                                      | Cloudflare                                                                                        |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| One project, Production + Preview envs      | Three Workers from `wrangler.jsonc`: `konnector-crm-preview`, `-staging`, `-production`           |
| `regions: ["iad1"]`                         | `placement.region: "aws:us-east-1"` (next to Supabase East US)                                    |
| Vercel Cron (`vercel.json`), daily on Hobby | Cron Triggers in `wrangler.jsonc`, back to every 5 / 15 minutes; `cloudflare/worker.ts` runs them |
| `vercel build` / `vercel deploy`            | `pnpm cf:build` / `opennextjs-cloudflare deploy --env <env>` in the Deploy workflow               |
| Vercel Git previews per PR                  | Preview workflow uploads a version of the demo Worker with alias `pr-<number>`                    |
| Vercel env store (+ Supabase integration)   | Worker secrets (`wrangler secret put` or dashboard); `NEXT_PUBLIC_*` as GitHub environment values |
| Deployment Protection on previews           | Cloudflare Access on the preview Worker                                                           |
| Vercel Logs, log drains                     | Workers Logs (7 days), Logpush for longer retention                                               |
| Promote a previous deployment               | `wrangler rollback --env production` or Deployments → Rollback in the dashboard                   |

## Before launch: stay on Vercel's free plan

The business hasn't started, and Cloudflare's Free plan can't run the CRM (CPU limit above). Until launch, keep the
current Vercel Hobby deployment: it costs nothing and keeps working after this change merges (`vercel.json` stays,
and the Cloudflare workflows stay off until their repository variables are set). At launch, subscribe to Workers Paid
and follow `docs/DEPLOY.md`; that is also when Vercel would need Pro for commercial use.

## Decision

Pending the PO: host on **Cloudflare Workers Paid** with the **OpenNext** adapter, three Workers (preview, staging,
production), placement in `aws:us-east-1`. Supabase, sign-in and migrations-before-deploy stay as in ADR 0001.

## Consequences

- `vercel.json` stays until cutover day (`docs/DEPLOY.md` step 5). Vercel's GitHub app is still connected: the file
  keeps Vercel from auto-deploying `main` and keeps its daily crons, so the current Vercel deployment runs unchanged
  until Cloudflare production is live. Then delete the file, Vercel's cron jobs and the Vercel project together.
- CI builds the Worker and runs the e2e suite on workerd as well as on `next start`, so a change that breaks on
  Workers fails the PR.
- `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` are inlined at build time, so they live in the GitHub
  environments, not only in Cloudflare.
- Middleware must stay edge-compatible while we use OpenNext.
- Setup steps: `docs/DEPLOY.md`.
