-- Fshirja e një personi (FR-90, FR-91, A-06, Hapi 4, seksioni 7).
-- Personi, lidhjet dhe bashkimet e tij shkojnë në kosh me një operacion të
-- vetëm, që të rikthehen bashkë. Kthen ID-në e operacionit.
create function api.delete_person(
  p_tree_id uuid,
  p_person_id uuid,
  p_version integer,
  p_connection_count integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  relative_ids uuid[];
  person_version integer;
  operation_id uuid;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'delete_person');

  -- Një element për çdo lidhje dhe bashkim aktiv: personi në anën tjetër
  relative_ids := array(
    select case when l.parent_id = p_person_id then l.child_id else l.parent_id end
    from app.parent_child as l
    where l.tree_id = p_tree_id
      and p_person_id in (l.parent_id, l.child_id)
      and l.deleted_at is null
    union all
    select case when u.partner_a_id = p_person_id then u.partner_b_id else u.partner_a_id end
    from app.unions as u
    where u.tree_id = p_tree_id
      and p_person_id in (u.partner_a_id, u.partner_b_id)
      and u.deleted_at is null
  );

  -- Personi dhe të afërmit bllokohen bashkë, sipas ID-së (K-AR-2)
  perform 1
  from app.persons as p
  where p.tree_id = p_tree_id and p.id = any (relative_ids || p_person_id)
  order by p.id
  for update;

  perform app.require_editable_persons(p_tree_id, array[p_person_id]);

  -- Lidhjet e një personi të kufizuar nga operatori nuk fshihen, as tërthorazi.
  -- Gabimi nuk tregon se cili person është.
  if exists (
    select 1 from app.persons as p
    where p.id = any (relative_ids) and p.restricted_by_operator
  ) then
    raise exception 'relative_restricted';
  end if;

  select p.version into person_version
  from app.persons as p
  where p.id = p_person_id;

  -- Owner-i konfirmoi një numër lidhjesh dhe bashkimesh. Kur ai ka ndryshuar,
  -- duhet ta shohë përsëri.
  if p_version is distinct from person_version
    or p_connection_count is distinct from cardinality(relative_ids)
  then
    raise exception 'version_conflict';
  end if;

  insert into app.delete_operations (tree_id, actor_user_id)
  values (p_tree_id, app.current_user_id())
  returning id into operation_id;

  update app.persons as p
  set deleted_at = now(), delete_op_id = operation_id, updated_by = app.current_user_id()
  where p.id = p_person_id;

  -- Lidhja e fëmijës me partnerin tjetër mbetet dhe e ruan union_id, që
  -- grupimi të kthehet bashkë me bashkimin.
  update app.unions as u
  set deleted_at = now(), delete_op_id = operation_id, updated_by = app.current_user_id()
  where u.tree_id = p_tree_id
    and p_person_id in (u.partner_a_id, u.partner_b_id)
    and u.deleted_at is null;

  update app.parent_child as l
  set deleted_at = now(), delete_op_id = operation_id, updated_by = app.current_user_id()
  where l.tree_id = p_tree_id
    and p_person_id in (l.parent_id, l.child_id)
    and l.deleted_at is null;

  return operation_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

alter function api.delete_person(uuid, uuid, integer, integer) owner to app_owner;
grant execute on function api.delete_person(uuid, uuid, integer, integer) to authenticated;
