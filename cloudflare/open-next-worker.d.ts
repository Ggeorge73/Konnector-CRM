// "open-next-worker" is an alias (wrangler.jsonc → "alias") for .open-next/worker.js, which
// `opennextjs-cloudflare build` generates. Declared here so cloudflare/worker.ts typechecks before a build.
declare module "open-next-worker" {
  const handler: {
    fetch(request: Request, env: unknown, ctx: unknown): Promise<Response>;
  };
  export default handler;
}
