import { createHash } from "node:crypto";
import { z } from "zod";
import { verifyBody } from "@/lib/integration/signing";
import type { Opportunity } from "@/lib/domain/types";

const services = [
  ["Technology Integration Specialist", "systems_integration"],
  ["Technology sales and sourcing", "reselling"],
  ["Project and program management", "advisory"],
  ["Product management and strategy", "advisory"],
  ["Technology implementation and adoption", "implementation"],
  ["Specialist staffing and teaming", "staffing"],
] as const satisfies readonly (readonly [string, Opportunity["service_lines"][number]])[];

const field = (max: number) =>
  z
    .string()
    .trim()
    .max(max)
    .refine((s) => !s.includes("\0"));
const enquiry = z.object({
  event: z.literal("website.enquiry"),
  source: z.literal("inbound"),
  stage: z.literal("signal"),
  lead: z.object({
    name: field(120).refine(Boolean),
    organization: field(160).refine(Boolean),
    email: field(254).refine((s) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s)),
    sector: z.enum(["Private sector", "Public sector", "Not sure yet"]),
    message: field(4000).refine((s) => s.length >= 10),
    receivedAt: z.iso.datetime({ offset: true }),
    service: field(120).default(""),
    page: field(200).default(""),
    deadline: field(120).default(""),
  }),
});

export type WebsiteLead = z.infer<typeof enquiry>["lead"];

function classify(lead: WebsiteLead) {
  // Current Site Walk embeds the service in a prompt. A structured selection takes precedence.
  const message = lead.message.toLowerCase();
  const found = services.find(([name], i) =>
    lead.service
      ? name.toLowerCase() === lead.service.toLowerCase()
      : message.startsWith("service 0" + (i + 1) + ", " + name.toLowerCase() + ":") ||
        (i === 0 && message.startsWith("integration assessment:")),
  );
  return { service: lead.service || found?.[0] || "", line: found?.[1] ?? "advisory" };
}

export interface WebsiteArgs {
  p_key: string;
  p_lead: WebsiteLead;
  p_service_line: Opportunity["service_lines"][number];
  p_owner_email: string;
}

export async function receiveWebsiteEnquiry(req: Request, secret: string, owner: string, save: (args: WebsiteArgs) => Promise<void>) {
  const reply = (status: number) => Response.json({ ok: status === 200 }, { status, headers: { "Cache-Control": "no-store" } });
  if (!secret.trim()) return reply(503);
  const max = 32768;
  if (Number(req.headers.get("content-length")) > max) return reply(413);
  const reader = req.body?.getReader();
  if (!reader) return reply(400);
  const parts: Uint8Array[] = [];
  let size = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > max) {
        await reader.cancel();
        return reply(413);
      }
      parts.push(value);
    }
  } catch {
    return reply(400);
  }
  const body = Buffer.concat(parts).toString("utf8");
  if (!verifyBody(body, req.headers.get("x-konnector-signature"), secret).ok) return reply(401);
  let data: unknown;
  try {
    data = JSON.parse(body);
  } catch {
    return reply(400);
  }
  const parsed = enquiry.safeParse(data);
  if (!parsed.success) return reply(422);
  const { lead } = parsed.data;
  const { service, line } = classify(lead);
  const receivedAt = new Date(lead.receivedAt).toISOString();
  const key =
    "website.enquiry:" +
    createHash("sha256")
      .update(JSON.stringify([receivedAt, lead.email.toLowerCase()]))
      .digest("hex");
  try {
    await save({ p_key: key, p_lead: { ...lead, service, receivedAt }, p_owner_email: owner, p_service_line: line });
    return reply(200);
  } catch {
    console.error("[website.enquiry] transaction failed", key);
    return reply(503);
  }
}
