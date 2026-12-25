-- Funksionet api të trungjeve (FR-60, FR-76, FR-84, P-09, SEC-38).

-- 1. Ndihmësit
create function app.clean_tree_name(p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  cleaned text := regexp_replace(p_value, '^\s+|\s+$', '', 'g');
begin
  if cleaned is null or char_length(cleaned) not between 1 and 100 then
    raise exception 'invalid_tree_name';
  end if;

  return cleaned;
end;
$$;

-- Bllokon trungun deri në fund të transaksionit. Thirret vetëm pas
-- kontrollit të rolit, që një i huaj të mos bllokojë dot trungun.
create function app.lock_tree(p_tree_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform 1 from app.trees where id = p_tree_id for update;
end;
$$;

-- Lista e vetme e përjashtimeve të FR-84: çfarë lejohet kur trungu
-- është në pritje të fshirjes.
create function app.require_writable(p_tree_id uuid, p_action text)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  tree_status text;
begin
  select t.status into tree_status
  from app.trees as t
  where t.id = p_tree_id;

  if tree_status = 'ACTIVE' then
    return;
  end if;

  if tree_status = 'PENDING_DELETION'
    and p_action in ('revoke_viewer', 'viewer_leaves')
  then
    return;
  end if;

  raise exception 'tree_read_only';
end;
$$;

-- Sa trungje ka përdoruesi si Owner, krahasuar me kufirin e P-09.
-- Thirret me rreshtin e profilit të bllokuar.
create function app.require_owner_slot(p_user_id uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  max_owned integer;
  owned integer;
begin
  -- strict: nëse kufiri mungon te settings, veprimi dështon
  select s.value into strict max_owned
  from app.settings as s
  where s.key = 'max_owned_trees';

  select count(*) into owned
  from app.memberships as m
  join app.trees as t on t.id = m.tree_id
  where m.user_id = p_user_id
    and m.role = 'OWNER'
    and m.status = 'ACTIVE'
    and t.status <> 'DELETING';

  if owned >= max_owned then
    raise exception 'owner_limit';
  end if;
end;
$$;

-- 2. Trungjet e mia, me rolin tim
create function api.my_trees()
returns table (
  id uuid,
  name text,
  status text,
  role text,
  deletion_due_at timestamptz,
  created_at timestamptz
)
language sql
stable
set search_path = ''
as $$
  select t.id, t.name, t.status, m.role, t.deletion_due_at, t.created_at
  from app.trees as t
  join app.memberships as m on m.tree_id = t.id
  where m.user_id = (select auth.uid())
  order by t.created_at, t.id;
$$;

-- 3. Krijimi. Krijuesi bëhet Owner në të njëjtin transaksion.
create function api.create_tree(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  current_user_id uuid := app.current_user_id();
  new_tree_id uuid;
begin
  if current_user_id is null then
    raise exception 'not_authenticated';
  end if;

  -- Bllokimi i profilit nuk lejon që dy krijime njëkohësisht
  -- ta kalojnë bashkë kufirin
  perform 1 from app.profiles where user_id = current_user_id for update;

  if not found then
    raise exception 'profile_not_found';
  end if;

  perform app.require_owner_slot(current_user_id);

  insert into app.trees (name, created_by, updated_by)
  values (app.clean_tree_name(p_name), current_user_id, current_user_id)
  returning id into new_tree_id;

  insert into app.memberships (tree_id, user_id, role)
  values (new_tree_id, current_user_id, 'OWNER');

  return new_tree_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 4. Riemërtimi
create function api.rename_tree(p_tree_id uuid, p_name text)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'rename_tree');

  update app.trees
  set
    name = app.clean_tree_name(p_name),
    updated_by = app.current_user_id(),
    updated_at = now()
  where id = p_tree_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 5. Pronari dhe të drejtat, funksion pas funksioni
alter function app.clean_tree_name(text) owner to app_owner;
alter function app.lock_tree(uuid) owner to app_owner;
alter function app.require_writable(uuid, text) owner to app_owner;
alter function app.require_owner_slot(uuid) owner to app_owner;
alter function api.my_trees() owner to app_owner;
alter function api.create_tree(text) owner to app_owner;
alter function api.rename_tree(uuid, text) owner to app_owner;

grant execute on function api.my_trees() to authenticated;
grant execute on function api.create_tree(text) to authenticated;
grant execute on function api.rename_tree(uuid, text) to authenticated;
