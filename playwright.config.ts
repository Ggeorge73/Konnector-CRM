import { defineConfig, devices } from "@playwright/test";

const PORT = Number(process.env.E2E_PORT ?? 3100);
const executablePath = process.env.PW_CHROMIUM_PATH || undefined;

const serverEnv = {
  DATA_BACKEND: "demo",
  ALLOW_DEMO_RESET: "true",
  MOCK_KONNECT_HUB: "true",
  KONNECT_HUB_BASE_URL: `http://localhost:${PORT}/api/mock-konnect-hub`,
  CRON_SECRET: "e2e-cron",
  COPILOT_MODE: "demo",
};

// E2E_RUNTIME=worker runs the suite against the Cloudflare Worker (workerd, after `pnpm cf:build`) instead of
// `next start`. Wrangler doesn't pass the process environment to the Worker, so the settings go in as --var flags.
const onWorker = process.env.E2E_RUNTIME === "worker";
const workerVars = Object.entries(serverEnv)
  .map(([key, value]) => `--var ${key}:${value}`)
  .join(" ");

export default defineConfig({
  testDir: "e2e",
  timeout: 60_000,
  fullyParallel: false,
  workers: 1,
  retries: process.env.CI ? 1 : 0,
  outputDir: process.env.PW_OUTPUT ?? "test-results",
  reporter: process.env.CI ? [["github"], ["list"]] : "list",
  use: { baseURL: `http://localhost:${PORT}`, trace: "retain-on-failure", launchOptions: { executablePath } },
  projects: [
    { name: "desktop", use: { ...devices["Desktop Chrome"], viewport: { width: 1440, height: 900 } } },
    { name: "mobile", use: { ...devices["Pixel 7"], viewport: { width: 390, height: 844 } }, testMatch: /smoke/ },
  ],
  webServer: {
    command: onWorker ? `pnpm exec opennextjs-cloudflare preview --port ${PORT} ${workerVars}` : `pnpm start -p ${PORT}`,
    url: `http://localhost:${PORT}/login`,
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
    env: serverEnv,
  },
});
