-- One-time, identity-bound, two-person Super Admin bootstrap.
-- Only Devansh may request; only the independently authenticated MAVERIQODE
-- account may approve. Approval atomically creates Devansh's platform role.
create schema if not exists app_private;

create table if not exists app_private.super_admin_bootstrap (
  id uuid primary key default gen_random_uuid(),
  requested_by uuid not null references auth.users(id) on delete restrict,
  approved_by uuid references auth.users(id) on delete restrict,
  status text not null check (status in ('pending', 'completed')),
  requested_at timestamptz not null default now(),
  approved_at timestamptz,
  completed_at timestamptz,
  constraint super_admin_bootstrap_approval_pair check (
    (status = 'pending' and approved_by is null and approved_at is null and completed_at is null)
    or
    (status = 'completed' and approved_by is not null and approved_at is not null and completed_at is not null)
  )
);

create unique index if not exists super_admin_bootstrap_one_pending
  on app_private.super_admin_bootstrap (status) where status = 'pending';

create table if not exists app_private.super_admin_bootstrap_events (
  id bigint generated always as identity primary key,
  bootstrap_id uuid not null references app_private.super_admin_bootstrap(id) on delete restrict,
  actor_id uuid not null references auth.users(id) on delete restrict,
  event_type text not null check (event_type in ('requested', 'approved_and_granted')),
  occurred_at timestamptz not null default now()
);

alter table app_private.super_admin_bootstrap enable row level security;
alter table app_private.super_admin_bootstrap_events enable row level security;
revoke all on schema app_private from public, anon, authenticated;
grant usage on schema app_private to service_role;
revoke all on app_private.super_admin_bootstrap, app_private.super_admin_bootstrap_events from public, anon, authenticated;
grant select, insert, update on app_private.super_admin_bootstrap to service_role;
grant select, insert on app_private.super_admin_bootstrap_events to service_role;
grant usage, select on sequence app_private.super_admin_bootstrap_events_id_seq to service_role;

create or replace function public.super_admin_bootstrap_transition(
  p_actor uuid,
  p_action text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, app_private
as $$
declare
  v_request app_private.super_admin_bootstrap%rowtype;
  v_devansh constant uuid := '4b04643b-0592-4a31-b722-3a86bfbe88d1'::uuid;
  v_maveriqode constant uuid := '1b53c66d-1fe2-4c33-8008-bf27b2974d8c'::uuid;
begin
  if p_actor is null or p_action not in ('request', 'approve', 'status') then
    raise exception 'invalid_request' using errcode = '22023';
  end if;
  if p_actor not in (v_devansh, v_maveriqode) then
    raise exception 'not_authorized' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('ethical_learner_super_admin_bootstrap_v1', 0));

  if p_action = 'request' then
    if p_actor <> v_devansh then
      raise exception 'only_primary_admin_may_request' using errcode = '42501';
    end if;
    if exists (
      select 1 from public.role_assignments
      where role = 'super_admin'::public.app_role
        and scope_type = 'platform' and status = 'active'
    ) then
      return jsonb_build_object('status', 'already_initialized');
    end if;
    select * into v_request from app_private.super_admin_bootstrap
      order by requested_at desc limit 1;
    if found then
      return jsonb_build_object('status', v_request.status, 'request_id', v_request.id);
    end if;
    insert into app_private.super_admin_bootstrap(requested_by, status)
      values (v_devansh, 'pending') returning * into v_request;
    insert into app_private.super_admin_bootstrap_events(bootstrap_id, actor_id, event_type)
      values (v_request.id, v_devansh, 'requested');
    return jsonb_build_object('status', 'pending', 'request_id', v_request.id);
  end if;

  select * into v_request from app_private.super_admin_bootstrap
    order by requested_at desc limit 1 for update;

  if p_action = 'status' then
    if not found then
      return jsonb_build_object('status', 'not_started');
    end if;
    return jsonb_build_object(
      'status', v_request.status,
      'request_id', v_request.id,
      'requested_at', v_request.requested_at,
      'approved_at', v_request.approved_at,
      'completed_at', v_request.completed_at
    );
  end if;

  if p_actor <> v_maveriqode then
    raise exception 'only_independent_approver_may_approve' using errcode = '42501';
  end if;
  if not found or v_request.status <> 'pending' or v_request.requested_by <> v_devansh then
    raise exception 'no_pending_bootstrap_request' using errcode = 'P0002';
  end if;
  if v_request.requested_by = p_actor then
    raise exception 'requester_cannot_approve_own_request' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.role_assignments
    where role = 'super_admin'::public.app_role
      and scope_type = 'platform' and status = 'active'
  ) then
    raise exception 'super_admin_already_exists' using errcode = '23505';
  end if;

  insert into public.role_assignments (
    user_id, role, scope_type, institution_id, branch_id,
    institution_membership_id, status, assigned_by
  ) values (
    v_devansh, 'super_admin'::public.app_role, 'platform', null, null,
    null, 'active', v_maveriqode
  );

  update app_private.super_admin_bootstrap
    set approved_by = v_maveriqode, approved_at = now(),
        completed_at = now(), status = 'completed'
    where id = v_request.id
    returning * into v_request;

  insert into app_private.super_admin_bootstrap_events(bootstrap_id, actor_id, event_type)
    values (v_request.id, v_maveriqode, 'approved_and_granted');

  return jsonb_build_object('status', 'completed', 'request_id', v_request.id);
end;
$$;

revoke all on function public.super_admin_bootstrap_transition(uuid, text) from public, anon, authenticated;
grant execute on function public.super_admin_bootstrap_transition(uuid, text) to service_role;
