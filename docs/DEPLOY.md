# Deploying Konnector CRM

Decided in `docs/adr/0002-cloudflare-workers.md` (hosting) and `docs/adr/0001-hosting.md` (database and sign-in):
**Cloudflare Workers** (Paid plan) for the app, built with the **OpenNext** adapter; **Supabase** for the database,
auth and storage; sign-in with **Google + magic link** limited to `konnectorllc.com`.

Think of it as three copies of the same shop: a showroom with dummy stock (preview), a rehearsal store (staging) and
the real store (production). Each copy is a Worker defined in `wrangler.jsonc`.

| Environment | Worker                     | How it deploys                                                        | Data                            |
| ----------- | -------------------------- | --------------------------------------------------------------------- | ------------------------------- |
| Preview     | `konnector-crm-preview`    | `Preview` workflow on every pull request: a version aliased `pr-<n>`  | Demo store (no real data)       |
| Staging     | `konnector-crm-staging`    | `Deploy` workflow after CI is green on `main`: build, migrate, deploy | Supabase **staging** project    |
| Production  | `konnector-crm-production` | `Deploy` workflow, run by hand with target `production`               | Supabase **production** project |

The Deploy workflow builds first, then migrates, then deploys. A failed build never touches the database, and
migrations always land before the code that needs them.

## Local commands

| Task                                   | Command                                                                                                                                    |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Build the Worker                       | `pnpm cf:build` (runs `next build`, then bundles `.open-next/worker.js`)                                                                   |
| Run the built Worker locally (workerd) | `pnpm cf:preview` → http://localhost:8787, demo data                                                                                       |
| e2e suite against the Worker           | `pnpm cf:build && E2E_RUNTIME=worker pnpm test:e2e`                                                                                        |
| Fire a Cron Trigger locally            | `pnpm exec opennextjs-cloudflare preview --test-scheduled`, then `curl "http://localhost:8787/cdn-cgi/handler/scheduled?cron=*/5+*+*+*+*"` |

Local secrets for `cf:preview` go in `.dev.vars` (git-ignored), e.g. `CRON_SECRET=local`.

## One-time setup (owner: PO / IT)

Work through these in order. No secret ever goes in the repository. Each one lives in Supabase, Cloudflare or GitHub.

### 1. Supabase: two projects (Free now, production to Pro at go-live)

1. In a Supabase organisation called **Konnector LLC**, create projects `konnector-crm-staging` and
   `konnector-crm-prod` in region **East US (N. Virginia)**. The Free plan is fine for now (ADR 0001 amendment).
2. **Go-live gate:** before real pipeline data is imported, upgrade the organisation to **Pro**. Then, on
   production, turn on **Database → Backups → Point-in-time recovery**. Free has no backups.
3. **Authentication → Providers**:
   - Turn on **Google**, using a Google Cloud OAuth client of type "Web application".
   - Turn on **Email** (magic link). Turn off email sign-up with password.
4. **Authentication → URL configuration**:
   - Site URL: the environment's app URL.
   - Redirect URLs: `<app URL>/auth/callback`.
5. Copy these four values for each project:
   - Project URL
   - `anon` key
   - `service_role` key (or a new **secret** API key)
   - Database connection string: **Session pooler**, port 5432

The migrations create the private `files` storage bucket and its access rules. Nothing needs creating by hand.

### 2. Cloudflare: plan, Workers, domains, secrets

1. In the Cloudflare account that holds konnectortech.com, subscribe to **Workers Paid** (Workers & Pages → Plans).
   The Free plan's 10 ms CPU limit per request is too low for server-rendered pages (ADR 0002).
2. Create an **API token** (My Profile → API Tokens → Create Token → template "Edit Cloudflare Workers"), scoped to
   this account. Note the **Account ID** (Workers & Pages → Overview, right-hand side).
3. Create the three Workers once, from a machine with the repo checked out and `CLOUDFLARE_API_TOKEN` /
   `CLOUDFLARE_ACCOUNT_ID` exported. Each command builds for that environment and deploys:

   ```bash
   DATA_BACKEND=demo NEXT_PUBLIC_DATA_BACKEND=demo pnpm cf:build && pnpm exec opennextjs-cloudflare deploy
   ```

   Staging and production are created by their first `Deploy` workflow run (step 4), after the secrets below exist.
   To create them empty first, run `pnpm exec wrangler secret put CRON_SECRET --env staging` (and `--env production`):
   Wrangler offers to create the Worker.

4. **Custom domains.** Workers & Pages → the Worker → Settings → Domains & Routes → **Add → Custom domain**. The
   domain's DNS must be on Cloudflare (konnectortech.com already is). For example `crm.konnectortech.com` (production)
   and `crm-staging.konnectortech.com` (staging). Production has no `workers.dev` URL on purpose; staging keeps one.
5. **Secrets** for staging and production (Worker → Settings → Variables and Secrets → Add → type **Secret**, or
   `pnpm exec wrangler secret put <NAME> --env staging|production`):

   | Secret                                                  | Production                | Staging                |
   | ------------------------------------------------------- | ------------------------- | ---------------------- |
   | `SUPABASE_SERVICE_ROLE_KEY`                             | prod project              | staging project        |
   | `CRON_SECRET`                                           | random, 32+ bytes         | different random value |
   | `APP_ENCRYPTION_KEY`                                    | `openssl rand -base64 32` | different value        |
   | `KONNECTOR_INTEGRATION_SECRET`                          | from Konnect Hub (S11)    | Konnect Hub staging    |
   | `LEAD_WEBHOOK_SECRET`, `LEAD_DEFAULT_OWNER_EMAIL`       | see `docs/WEBSITE.md`     | see `docs/WEBSITE.md`  |
   | `ANTHROPIC_API_KEY`                                     | set to enable Copilot     | optional               |
   | `RESEND_API_KEY`                                        | set for digests           | optional               |
   | `GOOGLE_CLIENT_ID/SECRET`, `MICROSOFT_CLIENT_ID/SECRET` | set (`docs/MAIL.md`)      | optional               |
   | `ERROR_WEBHOOK_URL`                                     | optional                  | optional               |

6. **Plain variables**, same screen, type **Text** (kept across deploys because `wrangler.jsonc` sets `keep_vars`):

   | Variable                                                                   | Production             | Staging                        |
   | -------------------------------------------------------------------------- | ---------------------- | ------------------------------ |
   | `KONNECT_HUB_BASE_URL`, `KONNECT_HUB_WEB_URL`                              | Konnect Hub production | Konnect Hub staging            |
   | `MOCK_KONNECT_HUB`                                                         | `false`                | `true` until S11, then `false` |
   | `DIGEST_FROM`, `COPILOT_MODE`, `MAIL_PROVIDER_MODE`, `MICROSOFT_TENANT_ID` | as `.env.example`      | as `.env.example`              |

   Set by the repository, don't add them in the dashboard: `DATA_BACKEND`, `NEXT_PUBLIC_DATA_BACKEND` and
   `ALLOWED_EMAIL_DOMAIN` (in `wrangler.jsonc`); `APP_URL` and `APP_COMMIT_SHA` (passed by the Deploy workflow).
   `ALLOW_DEMO_RESET` must **never** be set on staging or production.

7. **Protect previews.** Workers & Pages → `konnector-crm-preview` → Settings → Domains & Routes → turn on
   **Cloudflare Access** for `workers.dev` and Preview URLs, limited to `@konnectorllc.com` (or your team's emails).
   Previews hold only demo data, but they shouldn't be public.

The Worker runs in `aws:us-east-1` (`wrangler.jsonc` → `placement`), next to Supabase.

### 3. GitHub: secrets and environments for the workflows

Repository secrets (Settings → Secrets and variables → Actions):

| Secret                  | Value                        |
| ----------------------- | ---------------------------- |
| `CLOUDFLARE_API_TOKEN`  | the token from step 2.2      |
| `CLOUDFLARE_ACCOUNT_ID` | the account ID from step 2.2 |

Under **Settings → Environments**, create `staging` and `production` (add required reviewers to `production` so
releases need a click), and `preview` (no rules):

| Environment value               | Kind     | Value                                                              |
| ------------------------------- | -------- | ------------------------------------------------------------------ |
| `SUPABASE_DB_URL`               | secret   | that environment's session-pooler connection string                |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | secret   | that project's anon key (built into the browser bundle)            |
| `NEXT_PUBLIC_SUPABASE_URL`      | variable | that project's URL                                                 |
| `APP_URL`                       | variable | e.g. `https://crm.konnectortech.com`: origin only, no trailing `/` |

`NEXT_PUBLIC_*` values are inlined into the JavaScript at build time, which is why the workflow needs them, not only
Cloudflare. Changing one needs a new deploy.

Finally, set the repository variables (Settings → Secrets and variables → Actions → Variables):

- **`DEPLOY_ENABLED` = `true`**: merges to `main` deploy staging. Until then, nothing deploys automatically.
- **`PREVIEWS_ENABLED` = `true`**: every pull request gets a preview (needs the preview Worker from step 2.3).

### 4. First admin

There are no seed users in staging or production. Bootstrap each environment once, after its first migration:
see `docs/OPERATIONS.md` → "Bootstrap a new environment". It comes down to `pnpm db:bootstrap` before the first
sign-in, then `pnpm db:bootstrap --admin you@konnectorllc.com` after it. After that, everyone else waits on
the pending-access screen until an admin assigns them a role in Settings → Team.

### 5. Moving off Vercel

1. Finish steps 1–4 and release staging; check `/api/health`, sign in, and run each cron by hand
   (`docs/OPERATIONS.md` §3).
2. Release production on its Cloudflare custom domain. Update Supabase's Site URL and redirect URLs, the Google and
   Microsoft OAuth redirect URIs (`docs/MAIL.md`), Konnect Hub's CRM URL, and the website's `LEAD_WEBHOOK_URL` if the
   domain changed.
3. Retire Vercel in one go, so jobs never run twice and nothing deploys there by accident:
   - in Vercel, delete the project's Cron Jobs and disconnect its Git repository (Settings → Git);
   - in a PR, delete `vercel.json` (until then it stops Vercel auto-deploying `main` and holds Vercel's daily crons);
   - after a quiet week, delete the Vercel project.

## Cron Triggers

`wrangler.jsonc` declares the schedules for staging and production; `cloudflare/worker.ts` turns each one into a
`POST` to its route with `Authorization: Bearer $CRON_SECRET` (map in `src/lib/server/cron-schedule.ts`, kept in step
by a unit test). Times are UTC.

| Job                      | Schedule       |
| ------------------------ | -------------- |
| `/api/cron/integrations` | `*/5 * * * *`  |
| `/api/cron/mail-sync`    | `*/15 * * * *` |
| `/api/cron/daily`        | `55 10 * * *`  |

The preview Worker has no crons. See runs under Worker → Settings → Triggers → **Cron Events**, and the logs
(`docs/OPERATIONS.md` §2).

## Releasing

- **Preview:** open a pull request. The **View deployment** link on the PR opens
  `https://pr-<n>-konnector-crm-preview.<subdomain>.workers.dev`.
- **Staging:** merge a PR to `main`. When CI goes green, `Deploy` builds, migrates the staging database, deploys,
  and smoke-tests `/api/health` (it waits until the live commit matches).
- **Production:** go to Actions → **Deploy** → Run workflow → target `production`, and approve the environment
  gate. It builds, migrates production, deploys and smoke-tests `/api/health`.
- **Roll back the app:** Workers & Pages → `konnector-crm-production` → **Deployments** → pick the previous version →
  **Rollback**, or `pnpm exec wrangler rollback --env production`.
- **Roll back the database:** migrations are forward-only. Write a new migration that reverts the change, or
  restore with point-in-time recovery. See `docs/OPERATIONS.md`.
