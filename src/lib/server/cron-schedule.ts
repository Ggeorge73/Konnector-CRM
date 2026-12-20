/**
 * Cron Trigger schedules (wrangler.jsonc → triggers.crons) and the /api/cron/* route each one runs.
 * Used by the Cloudflare Worker entry (cloudflare/worker.ts). A unit test keeps this map and every
 * environment in wrangler.jsonc in step. Pure module: no `server-only`, because the Worker entry is
 * bundled outside Next.js.
 */
export const CRON_JOBS = {
  "*/5 * * * *": "/api/cron/integrations",
  "*/15 * * * *": "/api/cron/mail-sync",
  "55 10 * * *": "/api/cron/daily",
} as const satisfies Record<string, `/api/cron/${string}`>;

export type CronSchedule = keyof typeof CRON_JOBS;

/**
 * The request a Cron Trigger sends to its job: `POST` with `Authorization: Bearer $CRON_SECRET`, the same
 * call an external scheduler makes, so runCron() applies the usual auth check, logging and error reporting.
 * Returns null for a schedule that has no job (a stale trigger left in the dashboard).
 */
export function cronJobRequest(
  schedule: string,
  env: { CRON_SECRET?: string; APP_URL?: string },
): { path: string; request: Request } | null {
  const path = (CRON_JOBS as Record<string, string>)[schedule];
  if (!path) return null;
  const base = env.APP_URL || "http://localhost";
  const request = new Request(new URL(path, base), {
    method: "POST",
    headers: { authorization: `Bearer ${env.CRON_SECRET ?? ""}`, "user-agent": "cloudflare-cron" },
  });
  return { path, request };
}
