-- Verify API permissions using the seeded roles, then discard the temporary organization.
begin;
do $$
declare
  viewer uuid;
  other_org uuid;
begin
  if exists (
    select 1 from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prosecdef
      and (has_function_privilege('anon', p.oid, 'execute')
        or has_function_privilege('authenticated', p.oid, 'execute'))
  ) then raise exception 'Privileged function exposed through the public API'; end if;
  if (select count(*) from pg_class c
    where c.oid in ('public.quote_lines_internal'::regclass, 'public.consultants_public'::regclass)
      and c.reloptions @> array['security_invoker=true','security_barrier=true']) <> 2
  then raise exception 'Sensitive views must use invoker rights and security barriers'; end if;
  if has_schema_privilege('anon', 'kcrm_private', 'usage')
    or has_schema_privilege('authenticated', 'kcrm_private', 'create')
    or exists (select 1 from pg_proc p where p.pronamespace = 'kcrm_private'::regnamespace
      and has_function_privilege('anon', p.oid, 'execute'))
  then raise exception 'Unexpected private schema privilege'; end if;

  select id into strict viewer from public.users where role='admin' and archived_at is null limit 1;
  perform set_config('request.jwt.claims', json_build_object('sub', viewer, 'role', 'authenticated')::text, true);
  if not exists (select from public.quote_lines_internal) or not exists (select from public.consultants_public)
  then raise exception 'Missing same-organization fixture'; end if;
  insert into public.organizations(name) values ('Isolated test organization') returning id into other_org;
  update public.users set org_id = other_org where id = viewer;
end;
$$;
set local role authenticated;
do $$
begin
  if not public.is_leader() then raise exception 'Expected active admin'; end if;
  if exists (select from public.quote_lines_internal) or exists (select from public.consultants_public)
  then raise exception 'Cross-organization costs or consultant profiles visible'; end if;
end;
$$;
rollback;
