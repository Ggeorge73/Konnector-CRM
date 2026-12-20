# Website inquiries

The Cloudflare Pages handler in konnectortech_website/rebuild/functions/api/contact.js posts to `/api/integrations/website-enquiry`. Both the Site Walk text prompts and the separate service field are supported. This intake is separate from the Konnect Hub API.

## Activation

1. Use the existing Deploy workflow to apply migrations before publishing the CRM. Test in staging first. Check that DATA_BACKEND is supabase and the server has NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY. Demo deployments reject intake.
2. Set LEAD_DEFAULT_OWNER_EMAIL on the CRM Worker (Cloudflare secret or variable) to an active CRM admin, executive or BD user. An invalid setting fails closed. If omitted, only a single active organization is allowed and the oldest active admin, then executive, owns new leads. Existing active account owners with one of those roles retain ownership.
3. Set the same high-entropy LEAD_WEBHOOK_SECRET as a secret on both the CRM Worker and the website's Cloudflare Pages project. Use distinct staging and production secrets. Never expose the database key to the website. Redeploy the CRM after configuring its environment.
4. Set LEAD_WEBHOOK_URL in Cloudflare Pages to the deployed CRM HTTPS origin plus `/api/integrations/website-enquiry`. Deploy the website with the matching secret. Do not point production traffic at a preview. Remove the URL and redeploy to stop forwarding without disabling ordinary inbox notifications.
5. In staging send a labeled form entry. Expect one Signal opportunity with source Inbound, the account, the contact, one note and one owner alert. Replay the same signed event and verify counts do not change. Check the owner notification and the 48-hour deadline. Repeat the check in production only with an approved test or actual new inquiry.

## Contract and operations

POST JSON containing `event=website.enquiry`, `stage=signal`, `source=inbound` and a lead with name, email, organization, sector, message, receivedAt (ISO), and optional page, deadline and service. The sender uses X-Konnector-Signature with sha256= followed by the hexadecimal HMAC-SHA256 of the exact body. The endpoint responds 200 with ok=true only after commit or a committed replay. Missing configuration or a failed transaction returns 503. Invalid signatures return 401, malformed input 400 or 422, oversized input 413.

The service-role-only RPC commits the event, account, contact, opportunity, audit trail, plain timeline note and assignment together. It does not dispatch unrelated outbound sales webhooks. Integration events keep the received timestamp, a hashed key and opportunity ID. The original visitor details live in the CRM contact and activity. Inspect server logs for the error code when a save fails. Recover a delivery from the original ENQUIRIES record, preserving receivedAt and email. Do not resubmit the web form to retry. It generates a new timestamp.

Account matching uses case-insensitive, whitespace-normalized exact names in the selected organization. Multiple matches require manual reconciliation. Contacts match only within that account by email. Existing records are never overwritten. Replays use the normalized receipt instant and email. Separate inquiries from the same contact create separate opportunities.

New accounts use provisional US, tier C, prospect and Unclassified settings. Public sector defaults to government_local and public_bid. Other sectors use private and private_deal. Review these assumptions when qualifying. Value starts at USD 0. Integration maps to systems_integration, sales to reselling, project and product to advisory, implementation to implementation and staffing to staffing. General requests use advisory. The timeline keeps the original text and requested timing. The reply deadline uses 48 elapsed hours in the assignee’s time zone.

Run `pnpm test` and `pnpm test:rls` with a disposable PostgreSQL database as described in DATABASE.md. The SQL test runs after the seed and rolls back all test data.
