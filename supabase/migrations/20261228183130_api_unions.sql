-- Krijimi dhe ndryshimi i bashkimeve (FR-21, FR-22, FR-24, A-10).
-- Fshirja vjen në PR 4.3, bashkë me lidhjet që mbajnë union_id.

-- 1. Personi duhet të jetë në trung, jashtë koshit dhe i pakufizuar nga
-- operatori. Rreshti bllokohet, që gjendja të mos ndryshojë deri në fund.
create function app.require_editable_person(p_tree_id uuid, p_person_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  person app.persons;
begin
  select * into person
  from app.persons as p
  where p.tree_id = p_tree_id and p.id = p_person_id
  for share;

  if not found then
    raise exception 'person_not_found';
  end if;

  if person.deleted_at is not null then
    raise exception 'person_in_trash';
  end if;

  if person.restricted_by_operator then
    raise exception 'person_restricted';
  end if;
end;
$$;

alter function app.require_editable_person(uuid, uuid) owner to app_owner;

-- 2. Krijimi. Rendi i partnerëve nuk ka rëndësi. Kthen ID-në e bashkimit.
create function api.create_union(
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

  perform app.require_editable_person(p_tree_id, p_partner_1_id);
  perform app.require_editable_person(p_tree_id, p_partner_2_id);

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

-- 3. Ndryshimi i llojit, me optimistic locking. Kthen versionin e ri.
-- Partnerët nuk janë parametra, sepse nuk ndryshohen.
create function api.update_union(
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
  where u.tree_id = p_tree_id and u.id = p_union_id
  for update;

  if not found then
    raise exception 'union_not_found';
  end if;

  if old_union.deleted_at is not null then
    raise exception 'union_in_trash';
  end if;

  perform app.require_editable_person(p_tree_id, old_union.partner_a_id);
  perform app.require_editable_person(p_tree_id, old_union.partner_b_id);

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

alter function api.create_union(uuid, uuid, uuid, text) owner to app_owner;
alter function api.update_union(uuid, uuid, integer, text) owner to app_owner;

grant execute on function api.create_union(uuid, uuid, uuid, text) to authenticated;
grant execute on function api.update_union(uuid, uuid, integer, text) to authenticated;
