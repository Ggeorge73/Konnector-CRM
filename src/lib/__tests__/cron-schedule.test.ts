import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { CRON_JOBS, cronJobRequest } from "@/lib/server/cron-schedule";

/** wrangler.jsonc allows comments on their own lines and trailing commas; strip both, then JSON.parse. */
function readWranglerConfig() {
  const raw = readFileSync(fileURLToPath(new URL("../../../wrangler.jsonc", import.meta.url)), "utf8");
  const json = raw
    .split("\n")
    .filter((line) => !line.trim().startsWith("//"))
    .join("\n")
    .replace(/,(\s*[}\]])/g, "$1");
  return JSON.parse(json) as {
    triggers?: { crons?: string[] };
    vars?: Record<string, string>;
    env: Record<string, { triggers?: { crons?: string[] }; vars?: Record<string, string> }>;
  };
}

describe("Cloudflare Cron Triggers", () => {
  const config = readWranglerConfig();

  it.each(["staging", "production"])("%s schedules exactly the three jobs", (env) => {
    expect([...(config.env[env].triggers?.crons ?? [])].sort()).toEqual(Object.keys(CRON_JOBS).sort());
  });

  it("the demo preview Worker schedules no jobs", () => {
    expect(config.triggers?.crons ?? []).toEqual([]);
  });

  it("every job is an existing /api/cron route", () => {
    for (const path of Object.values(CRON_JOBS)) {
      const route = new URL(`../../app${path}/route.ts`, import.meta.url);
      expect(() => readFileSync(fileURLToPath(route))).not.toThrow();
    }
  });

  it("staging and production run on Supabase; the preview Worker stays on demo data", () => {
    for (const env of ["staging", "production"]) {
      expect(config.env[env].vars).toMatchObject({ DATA_BACKEND: "supabase", NEXT_PUBLIC_DATA_BACKEND: "supabase" });
      expect(config.env[env].vars).not.toHaveProperty("ALLOW_DEMO_RESET");
    }
    expect(config.vars).toMatchObject({ DATA_BACKEND: "demo", NEXT_PUBLIC_DATA_BACKEND: "demo" });
  });
});

describe("cronJobRequest", () => {
  it("POSTs to the job with the bearer secret, on APP_URL when set", () => {
    const job = cronJobRequest("*/15 * * * *", { CRON_SECRET: "s3cret", APP_URL: "https://crm.example.com" });
    expect(job?.path).toBe("/api/cron/mail-sync");
    expect(job?.request.method).toBe("POST");
    expect(job?.request.url).toBe("https://crm.example.com/api/cron/mail-sync");
    expect(job?.request.headers.get("authorization")).toBe("Bearer s3cret");
  });

  it("falls back to localhost without APP_URL", () => {
    expect(cronJobRequest("55 10 * * *", { CRON_SECRET: "x" })?.request.url).toBe("http://localhost/api/cron/daily");
  });

  it("returns null for a schedule with no job", () => {
    expect(cronJobRequest("0 0 * * *", { CRON_SECRET: "x" })).toBeNull();
  });
});
