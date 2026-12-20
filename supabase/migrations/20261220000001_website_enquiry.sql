-- Website intake is one transaction. The signed request is checked by the Next route.
-- No new public tables or user permissions. Do not retain the full brief in integration_events.
create or replace function public.record_website_enquiry(
  p_key text, p_lead jsonb, p_owner_email text, p_service_line text
) returns jsonb
language plpgsql security invoker set search_path = ''
as $$
declare
  event_id uuid;
  tenant uuid;
  fallback_owner uuid;
  assignee uuid;
  company uuid;
  person uuid;
  deal uuid;
  response_data jsonb;
  firm text := regexp_replace(btrim(p_lead->>'organization'), '\s+', ' ', 'g');
  visitor text := regexp_replace(btrim(p_lead->>'name'), '\s+', ' ', 'g');
  address text := lower(btrim(p_lead->>'email'));
  received timestamptz := (p_lead->>'receivedAt')::timestamptz;
  reply_by timestamptz := received + interval '48 hours';
  is_public boolean := p_lead->>'sector' = 'Public sector';
  odds integer;
  zone text;
begin
  -- A concurrent delivery waits for the first to commit or roll back.
  insert into public.integration_events(direction, event, idempotency_key, status, attempts, payload)
    values ('inbound', 'website.enquiry', p_key, 'pending', 1, jsonb_build_object('receivedAt', received))
    on conflict (direction, idempotency_key) do nothing returning id into event_id;
  if event_id is null then
    select response into strict response_data from public.integration_events
      where direction = 'inbound' and idempotency_key = p_key and status = 'processed' and event = 'website.enquiry';
    return response_data || '{"duplicate":true}'::jsonb;
  end if;

  -- A configured owner determines the tenant. Never silently route to another tenant.
  if nullif(btrim(p_owner_email), '') is not null then
    select u.id, u.org_id into strict fallback_owner, tenant
    from public.users u join public.organizations o on o.id = u.org_id
    where lower(u.email) = lower(btrim(p_owner_email)) and u.archived_at is null
      and u.role in ('admin','executive','bd') and o.archived_at is null;
  else
    select id into strict tenant from public.organizations where archived_at is null;
    select id into strict fallback_owner from public.users
      where org_id = tenant and archived_at is null and role in ('admin','executive')
      order by (role = 'admin') desc, created_at, id limit 1;
  end if;

  -- Serialize separate enquiries from the same company. No fuzzy merges or overwrites.
  perform pg_advisory_xact_lock(hashtextextended(tenant::text || ':' || lower(firm), 0));
  begin
    select a.id, u.id into strict company, assignee
      from public.accounts a left join public.users u on u.id = a.owner_id
        and u.org_id = tenant and u.archived_at is null and u.role in ('admin','executive','bd')
      where a.org_id = tenant and a.archived_at is null
        and lower(regexp_replace(btrim(a.name), '\s+', ' ', 'g')) = lower(firm);
  exception when no_data_found then
    insert into public.accounts(org_id, name, type, sector, country, owner_id, tier, status, description)
    values (tenant, firm, case when is_public then 'government_local' else 'private' end,
      'Unclassified', 'US', fallback_owner, 'C', 'prospect',
      'Website enquiry. Verify country, account type and sector during qualification.')
    returning id into company;
    insert into public.audit_log(org_id, action, entity, entity_id, after)
      values (tenant, 'account.created', 'accounts', company, jsonb_build_object('owner_id', fallback_owner, 'source', 'website'));
  end;
  assignee := coalesce(assignee, fallback_owner);
  select time_zone into strict zone from public.users where id = assignee;

  select id into person from public.contacts where org_id = tenant and account_id = company
    and archived_at is null and lower(btrim(email)) = address order by created_at, id limit 1;
  if person is null then
    insert into public.contacts(org_id, account_id, first_name, last_name, email, owner_id)
      values (tenant, company, left(split_part(visitor, ' ', 1), 80),
        left(coalesce(nullif(substr(visitor, length(split_part(visitor, ' ', 1)) + 2), ''), '(not given)'), 80),
        address, assignee) returning id into person;
    insert into public.audit_log(org_id, action, entity, entity_id, after)
      values (tenant, 'contact.created', 'contacts', person, jsonb_build_object('account_id', company, 'owner_id', assignee));
  end if;

  select (s->>'probability')::int into odds from public.organizations o,
    lateral jsonb_array_elements(o.settings->'stages') s where o.id = tenant and s->>'key' = 'signal' limit 1;
  insert into public.opportunities(org_id, name, account_id, owner_id, kind, stage, source, service_lines,
    value, currency, probability, next_step, next_step_due)
  values (tenant, 'Website enquiry: ' || firm, company, assignee,
    case when is_public then 'public_bid' else 'private_deal' end, 'signal', 'inbound', array[p_service_line],
    0, 'USD', coalesce(odds, 5), 'Reply to website enquiry by ' || to_char(reply_by at time zone zone, 'YYYY-MM-DD HH24:MI') || ' ' || zone,
    (reply_by at time zone zone)::date) returning id into deal;

  -- A visitor's text is a plain note, never a staff mention or assignment instruction.
  insert into public.activities(org_id, type, subject, body, occurred_at, related_type, related_id, account_id)
  values (tenant, 'note', 'Website enquiry from ' || visitor,
    concat_ws(E'\n', 'From: ' || visitor || ' <' || address || '>', 'Organization: ' || firm,
      'Sector: ' || (p_lead->>'sector'), 'Service: ' || coalesce(nullif(p_lead->>'service',''),'General enquiry'),
      'Requested timing: ' || coalesce(nullif(p_lead->>'deadline',''),'Not specified'),
      'Page: ' || coalesce(nullif(p_lead->>'page',''),'/'), '', p_lead->>'message'),
    received, 'opportunity', deal, company);
  insert into public.notifications(user_id, kind, title, body, href)
    values (assignee, 'assignment', 'New website enquiry: ' || firm, 'Review the brief and reply within 48 hours.',
      '/opportunities/' || deal::text);
  insert into public.audit_log(org_id, action, entity, entity_id, after)
    values (tenant, 'opportunity.created', 'opportunities', deal, jsonb_build_object(
      'owner_id', assignee, 'stage', 'signal', 'source', 'inbound', 'contact_id', person, 'event_id', event_id, 'value', 0));
  response_data := jsonb_build_object('opportunity_id', deal, 'duplicate', false);
  update public.integration_events set status = 'processed', response = response_data where id = event_id;
  return response_data;
end;
$$;
revoke all on function public.record_website_enquiry(text,jsonb,text,text) from public, anon, authenticated;
grant execute on function public.record_website_enquiry(text,jsonb,text,text) to service_role;
