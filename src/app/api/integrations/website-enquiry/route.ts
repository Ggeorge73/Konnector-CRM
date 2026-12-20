import { createClient } from "@supabase/supabase-js";
import { env } from "@/config/app";
import { receiveWebsiteEnquiry } from "@/lib/services/website-leads";

export const runtime = "nodejs";

export async function POST(req: Request) {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (env.dataBackend !== "supabase" || !url || !key) {
    return Response.json({ ok: false }, { status: 503 });
  }
  return receiveWebsiteEnquiry(req, process.env.LEAD_WEBHOOK_SECRET ?? "", process.env.LEAD_DEFAULT_OWNER_EMAIL ?? "", async (args) => {
    const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data, error } = await client.rpc("record_website_enquiry", { ...args });
    if (error || !data?.opportunity_id) {
      console.error("[website.enquiry] database error", error?.code ?? "empty_result");
      throw new Error("Lead not recorded");
    }
  });
}
