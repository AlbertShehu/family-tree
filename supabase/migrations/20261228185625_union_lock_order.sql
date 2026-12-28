-- Rregullim i PR 4.2: personat bllokohen para bashkimeve dhe sipas ID-së
-- rritëse (K-AR-2). Sjellja për përdoruesin nuk ndryshon.

-- 1. Të gjithë personat duhet të jenë në trung, jashtë koshit dhe të
-- pakufizuar nga operatori. Bllokohen, që gjendja të mos ndryshojë deri në fund.
create function app.require_editable_persons(p_tree_id uuid, p_person_ids uuid[])
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform 1
  from app.persons as p
  where p.tree_id = p_tree_id and p.id = any (p_person_ids)
  order by p.id
  for share;

  if exists (
    select 1
    from unnest(p_person_ids) as wanted (id)
    left join app.persons as p on p.tree_id = p_tree_id and p.id = wanted.id
    where p.id is null
  ) then
    raise exception 'person_not_found';
  end if;

  if exists (
    select 1 from app.persons as p
    where p.id = any (p_person_ids) and p.deleted_at is not null
  ) then
    raise exception 'person_in_trash';
  end if;

  if exists (
    select 1 from app.persons as p
    where p.id = any (p_person_ids) and p.restricted_by_operator
  ) then
    raise exception 'person_restricted';
  end if;
end;
$$;

alter function app.require_editable_persons(uuid, uuid[]) owner to app_owner;

-- 2. Krijimi i bashkimit
create or replace function api.create_union(
  p_tree_id uuid,
  p_partner_1_id uuid,
  p_partner_2_id uuid,
  p_type text
)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  new_union_id uuid;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'create_union');
  perform app.require_editable_persons(p_tree_id, array[p_partner_1_id, p_partner_2_id]);

  insert into app.unions (tree_id, partner_a_id, partner_b_id, type, created_by, updated_by)
  values (
    p_tree_id,
    least(p_partner_1_id, p_partner_2_id),
    greatest(p_partner_1_id, p_partner_2_id),
    p_type,
    app.current_user_id(), app.current_user_id()
  )
  returning id into new_union_id;

  return new_union_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when unique_violation then
    raise exception 'union_exists';
  when check_violation or not_null_violation then
    raise exception 'invalid_union_data';
end;
$$;

-- 3. Ndryshimi i llojit. Bashkimi lexohet pa bllokim, sepse trungu i bllokuar
-- i ndalon tashmë funksionet e tjera që e ndryshojnë.
create or replace function api.update_union(
  p_tree_id uuid,
  p_union_id uuid,
  p_version integer,
  p_type text
)
returns integer
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  old_union app.unions;
  new_version integer;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'update_union');

  select * into old_union
  from app.unions as u
  where u.tree_id = p_tree_id and u.id = p_union_id;

  if not found then
    raise exception 'union_not_found';
  end if;

  if old_union.deleted_at is not null then
    raise exception 'union_in_trash';
  end if;

  perform app.require_editable_persons(
    p_tree_id, array[old_union.partner_a_id, old_union.partner_b_id]
  );

  -- "is distinct from" refuzon edhe një version që mungon
  if p_version is distinct from old_union.version then
    raise exception 'version_conflict';
  end if;

  -- Pa ndryshim: versioni dhe historiku mbeten siç janë
  if p_type = old_union.type then
    return old_union.version;
  end if;

  update app.unions as u
  set type = p_type, updated_by = app.current_user_id()
  where u.id = p_union_id
  returning u.version into new_version;

  return new_version;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when check_violation or not_null_violation then
    raise exception 'invalid_union_data';
end;
$$;

-- 4. Ndihmësi i vjetër nuk përdoret më
drop function app.require_editable_person(uuid, uuid);
