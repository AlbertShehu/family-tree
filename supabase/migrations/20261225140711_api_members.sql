-- Funksionet api të anëtarëve (A-01, A-03, FR-65 deri FR-68, FR-73, FR-84).
-- Çdo ndryshim bllokon së pari trungun, prandaj dy veprime njëkohësisht
-- nuk e lënë dot trungun pa Owner (A-05, K-AR-2).

-- 1. Mbrojtja e Owner-it të fundit. Thirret me trungun e bllokuar.
create function app.require_other_owner(p_tree_id uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from app.memberships as m
    where m.tree_id = p_tree_id
      and m.user_id <> app.current_user_id()
      and m.role = 'OWNER'
      and m.status = 'ACTIVE'
  ) then
    raise exception 'last_owner';
  end if;
end;
$$;

-- 2. Anëtarët aktivë. Për një trung të huaj, RLS-ja nuk kthen asgjë.
create function api.list_members(p_tree_id uuid)
returns table (
  user_id uuid,
  display_name text,
  role text,
  joined_at timestamptz
)
language sql
stable
set search_path = ''
as $$
  select m.user_id, p.display_name, m.role, m.joined_at
  from app.memberships as m
  join app.profiles as p on p.user_id = m.user_id
  where m.tree_id = p_tree_id
  order by m.role, p.display_name, m.user_id;
$$;

-- 3. Largimi nga trungu
create function api.leave_tree(p_tree_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  member_role text;
begin
  perform app.require_member(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli lexohet përsëri pas bllokimit
  member_role := app.require_member(p_tree_id);

  if member_role = 'OWNER' then
    perform app.require_writable(p_tree_id, 'owner_leaves');
    perform app.require_other_owner(p_tree_id);
  else
    perform app.require_writable(p_tree_id, 'viewer_leaves');
  end if;

  update app.memberships
  set status = 'LEFT', ended_at = now()
  where tree_id = p_tree_id
    and user_id = app.current_user_id();
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 4. Kalimi vetë nga Owner në Viewer
create function api.downgrade_self(p_tree_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'downgrade_self');
  perform app.require_other_owner(p_tree_id);

  update app.memberships
  set role = 'VIEWER'
  where tree_id = p_tree_id
    and user_id = app.current_user_id();
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 5. Revokimi i një Viewer. Kundër një Owner-i nuk punon kurrë (FR-66).
create function api.revoke_viewer(p_tree_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  target_role text;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'revoke_viewer');

  select m.role into target_role
  from app.memberships as m
  where m.tree_id = p_tree_id
    and m.user_id = p_user_id
    and m.status = 'ACTIVE';

  if target_role is null then
    raise exception 'member_not_found';
  end if;

  if target_role = 'OWNER' then
    raise exception 'target_is_owner';
  end if;

  update app.memberships
  set status = 'REVOKED', ended_at = now()
  where tree_id = p_tree_id
    and user_id = p_user_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 6. Pronari dhe të drejtat, funksion pas funksioni
alter function app.require_other_owner(uuid) owner to app_owner;
alter function api.list_members(uuid) owner to app_owner;
alter function api.leave_tree(uuid) owner to app_owner;
alter function api.downgrade_self(uuid) owner to app_owner;
alter function api.revoke_viewer(uuid, uuid) owner to app_owner;

grant execute on function api.list_members(uuid) to authenticated;
grant execute on function api.leave_tree(uuid) to authenticated;
grant execute on function api.downgrade_self(uuid) to authenticated;
grant execute on function api.revoke_viewer(uuid, uuid) to authenticated;
