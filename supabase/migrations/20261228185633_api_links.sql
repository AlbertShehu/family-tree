-- Lidhjet prind-fëmijë: krijimi, ndryshimi dhe fshirja (FR-20, FR-22, FR-25, A-12).
-- Numri i prindërve nuk ka kufi (K-14).

-- 1. Ndihmësit

-- A është fëmija tashmë paraardhës i prindit? Atëherë lidhja do të mbyllte një
-- cikël. Llogariten të gjitha lidhjet aktive, me çdo lloj dhe siguri. "union"
-- i heq përsëritjet, prandaj kërkimi mbaron edhe kur degët takohen.
create function app.is_ancestor(p_tree_id uuid, p_ancestor_id uuid, p_person_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  with recursive ancestors (id) as (
    select l.parent_id
    from app.parent_child as l
    where l.tree_id = p_tree_id and l.child_id = p_person_id and l.deleted_at is null
    union
    select l.parent_id
    from ancestors as a
    join app.parent_child as l on l.tree_id = p_tree_id and l.child_id = a.id
    where l.deleted_at is null
  )
  select exists (select 1 from ancestors as a where a.id = p_ancestor_id);
$$;

-- Bashkimi i një lidhjeje është opsional, por kur jepet duhet të jetë aktiv.
-- Që prindi është partner në të, e kontrollon trigger-i i app.parent_child.
create function app.require_active_union(p_tree_id uuid, p_union_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  is_deleted boolean;
begin
  if p_union_id is null then
    return;
  end if;

  select u.deleted_at is not null into is_deleted
  from app.unions as u
  where u.tree_id = p_tree_id and u.id = p_union_id
  for share;

  if not found then
    raise exception 'union_not_found';
  end if;

  if is_deleted then
    raise exception 'union_in_trash';
  end if;
end;
$$;

-- Lidhja që do të ndryshohet: ekziston, nuk është në kosh, personat e saj
-- lejojnë ndryshime dhe versioni është i fundit.
create function app.require_editable_link(p_tree_id uuid, p_link_id uuid, p_version integer)
returns app.parent_child
language plpgsql
set search_path = ''
as $$
declare
  link app.parent_child;
begin
  select * into link
  from app.parent_child as l
  where l.tree_id = p_tree_id and l.id = p_link_id;

  if not found then
    raise exception 'link_not_found';
  end if;

  if link.deleted_at is not null then
    raise exception 'link_in_trash';
  end if;

  perform app.require_editable_persons(p_tree_id, array[link.parent_id, link.child_id]);

  -- "is distinct from" refuzon edhe një version që mungon
  if p_version is distinct from link.version then
    raise exception 'version_conflict';
  end if;

  return link;
end;
$$;

-- Emri i rregullit të shkelur te app.parent_child kthehet në një kod gabimi
create function app.raise_link_error(p_constraint text)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_constraint = 'parent_child_union_partner_check' then
    raise exception 'link_union_mismatch';
  end if;

  raise exception 'invalid_link_data';
end;
$$;

-- 2. Krijimi. Kthen ID-në e lidhjes.
create function api.link_parent(
  p_tree_id uuid,
  p_parent_id uuid,
  p_child_id uuid,
  p_type text,
  p_certainty text,
  p_union_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  new_link_id uuid;
  violated text;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'link_parent');
  perform app.require_editable_persons(p_tree_id, array[p_parent_id, p_child_id]);
  perform app.require_active_union(p_tree_id, p_union_id);

  -- Trungu është i bllokuar, prandaj asnjë lidhje tjetër nuk shtohet ndërkohë
  if app.is_ancestor(p_tree_id, p_child_id, p_parent_id) then
    raise exception 'link_cycle';
  end if;

  insert into app.parent_child (
    tree_id, parent_id, child_id, type, certainty, union_id, created_by, updated_by
  )
  values (
    p_tree_id, p_parent_id, p_child_id, p_type, p_certainty, p_union_id,
    app.current_user_id(), app.current_user_id()
  )
  returning id into new_link_id;

  return new_link_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when unique_violation then
    raise exception 'link_exists';
  when check_violation or not_null_violation then
    get stacked diagnostics violated = constraint_name;
    perform app.raise_link_error(violated);
end;
$$;

-- 3. Ndryshimi i llojit, sigurisë dhe bashkimit. Kthen versionin e ri.
create function api.update_link(
  p_tree_id uuid,
  p_link_id uuid,
  p_version integer,
  p_type text,
  p_certainty text,
  p_union_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  old_link app.parent_child;
  new_version integer;
  violated text;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'update_link');

  old_link := app.require_editable_link(p_tree_id, p_link_id, p_version);

  if (p_type, p_certainty, p_union_id)
    is not distinct from (old_link.type, old_link.certainty, old_link.union_id)
  then
    return old_link.version;
  end if;

  -- Një bashkim që nuk ndryshon mund të jetë në kosh bashkë me partnerin tjetër
  if p_union_id is distinct from old_link.union_id then
    perform app.require_active_union(p_tree_id, p_union_id);
  end if;

  update app.parent_child as l
  set
    type = p_type,
    certainty = p_certainty,
    union_id = p_union_id,
    updated_by = app.current_user_id()
  where l.id = p_link_id
  returning l.version into new_version;

  return new_version;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when check_violation or not_null_violation then
    get stacked diagnostics violated = constraint_name;
    perform app.raise_link_error(violated);
end;
$$;

-- 4. Fshirja: lidhja shkon në kosh. Kthen ID-në e operacionit, për rikthimin.
create function api.delete_link(p_tree_id uuid, p_link_id uuid, p_version integer)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  operation_id uuid;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'delete_link');
  perform app.require_editable_link(p_tree_id, p_link_id, p_version);

  insert into app.delete_operations (tree_id, actor_user_id)
  values (p_tree_id, app.current_user_id())
  returning id into operation_id;

  update app.parent_child as l
  set
    deleted_at = now(),
    delete_op_id = operation_id,
    updated_by = app.current_user_id()
  where l.id = p_link_id;

  return operation_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 5. Pronari dhe të drejtat, funksion pas funksioni
alter function app.is_ancestor(uuid, uuid, uuid) owner to app_owner;
alter function app.require_active_union(uuid, uuid) owner to app_owner;
alter function app.raise_link_error(text) owner to app_owner;
alter function app.require_editable_link(uuid, uuid, integer) owner to app_owner;
alter function api.link_parent(uuid, uuid, uuid, text, text, uuid) owner to app_owner;
alter function api.update_link(uuid, uuid, integer, text, text, uuid) owner to app_owner;
alter function api.delete_link(uuid, uuid, integer) owner to app_owner;

grant execute on function api.link_parent(uuid, uuid, uuid, text, text, uuid) to authenticated;
grant execute on function api.update_link(uuid, uuid, integer, text, text, uuid) to authenticated;
grant execute on function api.delete_link(uuid, uuid, integer) to authenticated;
