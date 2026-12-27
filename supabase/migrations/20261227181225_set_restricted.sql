-- Statusi "I kufizuar" nga Owner-i (A-14, FR-19, FR-84, SEC-35).

-- 1. Lista e përjashtimeve të FR-84 merr edhe ndezjen e kufizimit.
-- Fikja nuk është në listë, prandaj refuzohet gjatë pritjes.
create or replace function app.require_writable(p_tree_id uuid, p_action text)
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
    and p_action in ('revoke_viewer', 'viewer_leaves', 'restrict_person')
  then
    return;
  end if;

  raise exception 'tree_read_only';
end;
$$;

-- 2. Ndez ose fik kufizimin nga Owner-i. Kthen versionin e personit.
-- Nuk kërkon version (përjashtim i miratuar nga A-10): ndryshon vetëm një
-- vlerë, dhe mbrojtja nuk duhet të dështojë sepse dikush ndryshoi një fushë tjetër.
create function api.set_restricted(p_tree_id uuid, p_person_id uuid, p_restricted boolean)
returns integer
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  person app.persons;
  new_version integer;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree_shared(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);

  if p_restricted is null then
    raise exception 'invalid_person_data';
  end if;

  perform app.require_writable(
    p_tree_id,
    case when p_restricted then 'restrict_person' else 'unrestrict_person' end
  );

  select * into person
  from app.persons as p
  where p.tree_id = p_tree_id and p.id = p_person_id
  for update;

  if not found then
    raise exception 'person_not_found';
  end if;

  if person.deleted_at is not null then
    raise exception 'person_in_trash';
  end if;

  -- Kufizimi nga operatori e bën personin vetëm për lexim edhe për Owner-at
  if person.restricted_by_operator then
    raise exception 'person_restricted';
  end if;

  if person.restricted_by_owner = p_restricted then
    return person.version;
  end if;

  update app.persons as p
  set
    restricted_by_owner = p_restricted,
    updated_by = app.current_user_id()
  where p.id = p_person_id
  returning p.version into new_version;

  return new_version;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

alter function api.set_restricted(uuid, uuid, boolean) owner to app_owner;
grant execute on function api.set_restricted(uuid, uuid, boolean) to authenticated;
