-- Fshirja e një bashkimi (Hapi 4, seksioni 7). Lidhjet prind-fëmijë mbeten,
-- por humbasin grupimin sipas çiftit. Rikthimi nga koshi nuk e kthen grupimin.
create function api.delete_union(
  p_tree_id uuid,
  p_union_id uuid,
  p_version integer,
  p_link_count integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  old_union app.unions;
  child_ids uuid[];
  operation_id uuid;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'delete_union');

  select * into old_union
  from app.unions as u
  where u.tree_id = p_tree_id and u.id = p_union_id;

  if not found then
    raise exception 'union_not_found';
  end if;

  if old_union.deleted_at is not null then
    raise exception 'union_in_trash';
  end if;

  -- Një element për lidhje: fëmija i lidhur me të dy prindërit del dy herë
  child_ids := array(
    select l.child_id
    from app.parent_child as l
    where l.tree_id = p_tree_id and l.union_id = p_union_id and l.deleted_at is null
  );

  -- Partnerët dhe fëmijët bllokohen bashkë, sipas ID-së (K-AR-2)
  perform 1
  from app.persons as p
  where p.tree_id = p_tree_id
    and p.id = any (child_ids || old_union.partner_a_id || old_union.partner_b_id)
  order by p.id
  for share;

  perform app.require_editable_persons(
    p_tree_id, array[old_union.partner_a_id, old_union.partner_b_id]
  );

  if exists (
    select 1 from app.persons as p
    where p.id = any (child_ids) and p.restricted_by_operator
  ) then
    raise exception 'union_child_restricted';
  end if;

  -- Owner-i konfirmoi një numër lidhjesh. Kur ai ka ndryshuar, duhet ta shohë përsëri.
  if p_version is distinct from old_union.version
    or p_link_count is distinct from cardinality(child_ids)
  then
    raise exception 'version_conflict';
  end if;

  insert into app.delete_operations (tree_id, actor_user_id)
  values (p_tree_id, app.current_user_id())
  returning id into operation_id;

  update app.unions as u
  set
    deleted_at = now(),
    delete_op_id = operation_id,
    updated_by = app.current_user_id()
  where u.id = p_union_id;

  update app.parent_child as l
  set union_id = null, updated_by = app.current_user_id()
  where l.tree_id = p_tree_id and l.union_id = p_union_id and l.deleted_at is null;

  return operation_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

alter function api.delete_union(uuid, uuid, integer, integer) owner to app_owner;
grant execute on function api.delete_union(uuid, uuid, integer, integer) to authenticated;
