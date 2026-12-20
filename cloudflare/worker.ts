/**
 * Cloudflare Workers entry point (wrangler.jsonc → "main"). See docs/DEPLOY.md.
 *
 * - fetch: the Next.js app, as built by OpenNext (`pnpm cf:build` writes .open-next/worker.js).
 * - scheduled: each Cron Trigger calls its /api/cron/* route in-process with Bearer CRON_SECRET, so the
 *   jobs keep the auth check, structured logs and error reporting they have under any other scheduler.
 *   A failed job throws, which marks the invocation as failed in the Worker's Cron Events.
 */
import openNext from "open-next-worker";
import { cronJobRequest } from "../src/lib/server/cron-schedule";

interface Env {
  CRON_SECRET?: string;
  APP_URL?: string;
  [binding: string]: unknown;
}

interface ExecutionContext {
  waitUntil(promise: Promise<unknown>): void;
  passThroughOnException(): void;
}

interface ScheduledController {
  readonly cron: string;
  readonly scheduledTime: number;
}

const worker = {
  fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    return openNext.fetch(request, env, ctx);
  },

  async scheduled(controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    const job = cronJobRequest(controller.cron, env);
    if (!job) {
      const line = { cron: controller.cron, ts: new Date().toISOString(), level: "error", event: "cron.unknown_schedule" };
      console.error(JSON.stringify(line));
      return;
    }
    const res = await openNext.fetch(job.request, env, ctx);
    if (!res.ok) throw new Error(`${job.path} failed with HTTP ${res.status}`);
  },
};

export default worker;
