-- Run in the disposable RLS database after seeding. Never leave a synthetic lead.
begin;
set local role service_role;
do $$
declare
  lead jsonb := '{"name":"Test Contact","email":"staff@example.org","organization":"QA-Website-Company","sector":"Public sector","receivedAt":"2026-12-18T15:00:00Z","message":"Please integrate our systems.","deadline":"January"}';
  first_result jsonb;
  second_result jsonb;
  assigned_to text;
  deal uuid;
begin
  if has_function_privilege('anon','public.record_website_enquiry(text,jsonb,text,text)','execute')
    or has_function_privilege('authenticated','public.record_website_enquiry(text,jsonb,text,text)','execute') then
    raise exception 'Only the service role should execute website intake';
  end if;
  select email into strict assigned_to from public.users where role='admin' and archived_at is null order by id limit 1;
  -- An invalid service line fails after creating the account and contact.
  begin
    perform public.record_website_enquiry('test:website:1',lead,assigned_to,'not_a_service');
    raise exception 'Expected a constraint failure';
  exception when check_violation then null;
  end;
  if exists(select 1 from public.accounts where name=lead->>'organization')
    or exists(select 1 from public.integration_events where idempotency_key='test:website:1') then
    raise exception 'Partial save after failure';
  end if;
  first_result := public.record_website_enquiry('test:website:1',lead,assigned_to,'systems_integration');
  deal := (first_result->>'opportunity_id')::uuid;
  second_result := public.record_website_enquiry('test:website:1',lead,assigned_to,'systems_integration');
  if first_result->>'duplicate' <> 'false' or second_result->>'duplicate' <> 'true'
    or (second_result->>'opportunity_id')::uuid is distinct from deal then
    raise exception 'Replay must reuse opportunity';
  end if;
  if not exists(select 1 from public.opportunities where id=deal and stage='signal' and source='inbound'
    and kind='public_bid' and value=0 and service_lines=array['systems_integration'] and next_step_due='2026-12-20')
    or (select count(*) from public.activities where related_id=deal and body like '%January%')<>1
    or (select count(*) from public.notifications where href='/opportunities/'||deal::text)<>1
    or (select count(*) from public.audit_log where entity_id=deal)<>1 then
    raise exception 'Wrong pipeline, timeline, audit or notification';
  end if;
  perform public.record_website_enquiry('test:website:2',lead || '{"receivedAt":"2026-12-19T15:00:00Z"}'::jsonb,assigned_to,'advisory');
  if (select count(*) from public.accounts where name=lead->>'organization')<>1
    or (select count(*) from public.contacts c join public.accounts a on a.id=c.account_id where a.name=lead->>'organization')<>1
    or (select count(*) from public.opportunities o join public.accounts a on a.id=o.account_id where a.name=lead->>'organization')<>2 then
    raise exception 'Later enquiry must reuse account and contact only';
  end if;
end;
$$;
rollback;
