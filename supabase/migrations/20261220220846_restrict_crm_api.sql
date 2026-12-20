-- Keep privileged code outside the Data API. Only public is exposed in config.toml.
-- Moving each implementation preserves dependencies from compiled RLS policies.
-- Existing SQL bodies and RPC clients still resolve the public, invoker-only names.
create schema kcrm_private;
revoke all on schema kcrm_private from public, anon, authenticated, service_role;
grant usage on schema kcrm_private to authenticated, service_role;

alter function public.is_active_user() set schema kcrm_private;
create function public.is_active_user()
returns boolean language sql stable security invoker set search_path = ''
as $$
  select kcrm_private.is_active_user()
$$;
revoke all on function public.is_active_user() from public, anon, authenticated, service_role;
grant execute on function public.is_active_user() to authenticated, service_role;

alter function public.current_app_user() set schema kcrm_private;
create function public.current_app_user()
returns public.users language sql stable security invoker set search_path = ''
as $$
  select kcrm_private.current_app_user()
$$;
revoke all on function public.current_app_user() from public, anon, authenticated, service_role;
grant execute on function public.current_app_user() to authenticated, service_role;

alter function public.app_role() set schema kcrm_private;
create function public.app_role()
returns text language sql stable security invoker set search_path = ''
as $$
  select kcrm_private.app_role()
$$;
revoke all on function public.app_role() from public, anon, authenticated, service_role;
grant execute on function public.app_role() to authenticated, service_role;

alter function public.has_role(text[]) set schema kcrm_private;
create function public.has_role(variadic roles text[])
returns boolean language sql stable security invoker set search_path = ''
as $$
  select kcrm_private.has_role(variadic $1)
$$;
revoke all on function public.has_role(text[]) from public, anon, authenticated, service_role;
grant execute on function public.has_role(text[]) to authenticated, service_role;

alter function public.is_leader() set schema kcrm_private;
create function public.is_leader()
returns boolean language sql stable security invoker set search_path = ''
as $$
  select kcrm_private.is_leader()
$$;
revoke all on function public.is_leader() from public, anon, authenticated, service_role;
grant execute on function public.is_leader() to authenticated, service_role;

alter function public.can_see_opportunity(uuid) set schema kcrm_private;
create function public.can_see_opportunity(p_opportunity_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_opportunity($1) else false end
$$;
revoke all on function public.can_see_opportunity(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_opportunity(uuid) to authenticated, service_role;

alter function public.can_edit_opportunity(uuid) set schema kcrm_private;
create function public.can_edit_opportunity(p_opportunity_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_edit_opportunity($1) else false end
$$;
revoke all on function public.can_edit_opportunity(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_edit_opportunity(uuid) to authenticated, service_role;

alter function public.is_opportunity_owner(uuid) set schema kcrm_private;
create function public.is_opportunity_owner(p_opportunity_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.is_opportunity_owner($1) else false end
$$;
revoke all on function public.is_opportunity_owner(uuid) from public, anon, authenticated, service_role;
grant execute on function public.is_opportunity_owner(uuid) to authenticated, service_role;

alter function public.can_see_account(uuid) set schema kcrm_private;
create function public.can_see_account(p_account_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_account($1) else false end
$$;
revoke all on function public.can_see_account(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_account(uuid) to authenticated, service_role;

alter function public.can_see_quote(uuid) set schema kcrm_private;
create function public.can_see_quote(p_quote_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_quote($1) else false end
$$;
revoke all on function public.can_see_quote(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_quote(uuid) to authenticated, service_role;

alter function public.can_see_quote_cost(uuid) set schema kcrm_private;
create function public.can_see_quote_cost(p_quote_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_quote_cost($1) else false end
$$;
revoke all on function public.can_see_quote_cost(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_quote_cost(uuid) to authenticated, service_role;

alter function public.can_edit_quote(uuid) set schema kcrm_private;
create function public.can_edit_quote(p_quote_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_edit_quote($1) else false end
$$;
revoke all on function public.can_edit_quote(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_edit_quote(uuid) to authenticated, service_role;

alter function public.can_see_contact(uuid) set schema kcrm_private;
create function public.can_see_contact(p_contact_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_contact($1) else false end
$$;
revoke all on function public.can_see_contact(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_contact(uuid) to authenticated, service_role;

alter function public.can_see_client_item(uuid) set schema kcrm_private;
create function public.can_see_client_item(p_item_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_client_item($1) else false end
$$;
revoke all on function public.can_see_client_item(uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_client_item(uuid) to authenticated, service_role;

alter function public.can_see_record(text, uuid) set schema kcrm_private;
create function public.can_see_record(p_type text, p_id uuid)
returns boolean language sql stable security invoker set search_path = ''
as $$
  select case when kcrm_private.is_active_user() then kcrm_private.can_see_record($1, $2) else false end
$$;
revoke all on function public.can_see_record(text, uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_see_record(text, uuid) to authenticated, service_role;

alter function public.merge_accounts(uuid, uuid, jsonb) set schema kcrm_private;
create function public.merge_accounts(p_survivor uuid, p_loser uuid, p_patch jsonb default '{}'::jsonb)
returns jsonb language sql volatile security invoker set search_path = ''
as $$
  select kcrm_private.merge_accounts($1, $2, $3)
$$;
revoke all on function public.merge_accounts(uuid, uuid, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.merge_accounts(uuid, uuid, jsonb) to authenticated, service_role;

alter function public.merge_contacts(uuid, uuid, jsonb) set schema kcrm_private;
create function public.merge_contacts(p_survivor uuid, p_loser uuid, p_patch jsonb default '{}'::jsonb)
returns jsonb language sql volatile security invoker set search_path = ''
as $$
  select kcrm_private.merge_contacts($1, $2, $3)
$$;
revoke all on function public.merge_contacts(uuid, uuid, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.merge_contacts(uuid, uuid, jsonb) to authenticated, service_role;

-- A caller must never get the underlying cost columns just to use a view.
-- Return only the projection allowed for the signed-in user's own organization.
create function kcrm_private.visible_quote_lines()
returns setof public.quote_lines_internal
language sql stable security definer set search_path = ''
as $$
  select l.id, l.created_at, l.updated_at, l.created_by, l.archived_at,
    l.quote_id, l.position, l.item, l.description, l.qty, l.unit_cost, l.unit_price,
    l.oem_partner_account_id,
    case when l.unit_price = 0 then null
      else round((l.unit_price - l.unit_cost) / l.unit_price * 100, 2) end
  from public.quote_lines l
  join public.quotes q on q.id = l.quote_id
  join public.users u on u.id = auth.uid() and u.org_id = q.org_id
  where u.archived_at is null and u.role is not null
    and kcrm_private.can_see_quote_cost(q.id)
$$;

create function kcrm_private.visible_consultants()
returns setof public.consultants_public
language sql stable security definer set search_path = ''
as $$
  select c.id, c.created_at, c.updated_at, c.created_by, c.archived_at,
    c.org_id, c.full_name, c.title, c.email, c.skills, c.certifications, c.rate_bill, c.currency,
    c.availability_from, c.location, c.clearance, c.resume_file_id, c.status
  from public.consultants c
  join public.users u on u.id = auth.uid() and u.org_id = c.org_id
  where u.archived_at is null and u.role in ('admin', 'executive', 'delivery_lead', 'recruiter')
$$;

-- The schema was created in this migration and contains just the listed routines.
revoke all on all functions in schema kcrm_private from public, anon, authenticated, service_role;
grant execute on all functions in schema kcrm_private to authenticated, service_role;

create or replace view public.quote_lines_internal
with (security_invoker = true, security_barrier = true) as
  select * from kcrm_private.visible_quote_lines();
create or replace view public.consultants_public
with (security_invoker = true, security_barrier = true) as
  select * from kcrm_private.visible_consultants();

revoke all on public.quote_lines_internal, public.consultants_public from public, anon, authenticated, service_role;
grant select on public.quote_lines_internal, public.consultants_public to authenticated, service_role;
