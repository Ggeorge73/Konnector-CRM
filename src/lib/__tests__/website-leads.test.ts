import { describe, it, expect, vi } from "vitest";
import { signBody } from "@/lib/integration/signing";
import { receiveWebsiteEnquiry, type WebsiteArgs } from "@/lib/services/website-leads";

const secret = "test-only";
const lead = {
  name: "QA Tester",
  organization: "Sample Group",
  email: "visitor@example.org",
  receivedAt: "2026-12-20T18:00:00Z",
  sector: "Private sector",
  message: "Please discuss integration options.",
};
const body = (overrides = {}) =>
  JSON.stringify({ event: "website.enquiry", stage: "signal", source: "inbound", lead: { ...lead, ...overrides } });
const post = (raw: string, save: (args: WebsiteArgs) => Promise<void>, signature = signBody(raw, secret), key = secret) =>
  receiveWebsiteEnquiry(
    new Request("https://example.org/api/integrations/website-enquiry", {
      method: "POST",
      body: raw,
      headers: { "X-Konnector-Signature": signature },
    }),
    key,
    "",
    save,
  );

describe("website intake", () => {
  it("rejects invalid, unsigned, oversized or unconfigured deliveries before persistence", async () => {
    const save = vi.fn(async () => {});
    expect((await post(body(), save, "")).status).toBe(401);
    expect((await post(body(), save, signBody(body() + " ", secret))).status).toBe(401);
    expect((await post(body(), save, "", "")).status).toBe(503);
    expect((await post("{", save)).status).toBe(400);
    expect((await post(body({ email: "bad" }), save)).status).toBe(422);
    expect((await post(body({ receivedAt: "invalid" }), save)).status).toBe(422);
    expect((await post(body().replace("signal", "won"), save)).status).toBe(422);
    expect((await post("X".repeat(32769), save)).status).toBe(413);
    expect(save).not.toHaveBeenCalled();
  });
  it("accepts legacy and structured forms, with stable keys and no customer data in the response", async () => {
    const args: WebsiteArgs[] = [];
    const save = async (a: WebsiteArgs) => {
      args.push(a);
    };
    const first = await post(body({ message: "Service 01, Technology Integration Specialist: Please help us." }), save);
    expect(await first.json()).toEqual({ ok: true });
    await post(
      body({
        email: "VISITOR@example.org",
        receivedAt: "2026-12-20T13:00:00-05:00",
        service: "Specialist staffing and teaming",
        owner_id: "ignored",
      }),
      save,
    );
    await post(body({ receivedAt: "2026-12-20T18:01:00Z" }), save);
    expect(args.map((a) => a.p_service_line)).toEqual(["systems_integration", "staffing", "advisory"]);
    expect(args[1].p_lead).not.toHaveProperty("owner_id");
    expect(args[0].p_key).toEqual(args[1].p_key);
    expect(args[0].p_key).not.toContain(lead.email);
    expect(args[2].p_key).not.toEqual(args[1].p_key);
  });
  it("reports a retryable failure without returning database details", async () => {
    const result = await post(body(), async () => {
      throw new Error("unavailable");
    });
    expect(result.status).toBe(503);
    expect(await result.json()).toEqual({ ok: false });
  });
});
