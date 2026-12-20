import { defineCloudflareConfig } from "@opennextjs/cloudflare";

// OpenNext adapter for Cloudflare Workers (docs/DEPLOY.md). The app renders every signed-in page per request
// (force-dynamic) and has no ISR, so no incremental cache (R2/KV) is configured.
export default defineCloudflareConfig();
