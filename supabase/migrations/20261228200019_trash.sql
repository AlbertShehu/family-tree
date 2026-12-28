-- Lista e koshit dhe përmbledhja para rikthimit (FR-92 deri FR-94, K-10,
-- Hapi 4, seksioni 7).

-- 1. Afati i ruajtjes (FR-94). Këtë funksion e përdor edhe pastrimi në Fazën 5.
create function app.trash_expires_at(p_deleted_at timestamptz)
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select p_deleted_at + interval '90 days';
$$;

-- 2. Koshi, një rresht për çdo element. SECURITY INVOKER: operacionet e
-- fshirjes i sheh vetëm Owner-i (RLS), prandaj të tjerët marrin një listë bosh.
-- Owner-i i sheh të gjitha fushat, prandaj këtu nuk ka maskim.
create function api.trash(p_tree_id uuid)
returns table (
  operation_id uuid,
  deleted_at timestamptz,
  expires_at timestamptz,
  -- Bosh kur ai që e fshiu nuk është më anëtar
  deleted_by_name text,
  -- Rikthimi u kërkua, por ky element pret ose ka një konflikt
  is_waiting boolean,
  item_type text,
  item_id uuid,
  -- Personi vetë, prindi i lidhjes ose partneri i parë
  person_id uuid,
  first_name text,
  last_name text,
  -- Fëmija i lidhjes ose partneri i dytë. Bosh për një person.
  other_person_id uuid,
  other_first_name text,
  other_last_name text
)
language sql
stable
set search_path = ''
as $$
  with item as (
    select 1 as position, 'PERSON' as item_type, p.id, p.delete_op_id,
      p.id as person_id, null::uuid as other_id
    from app.persons as p
    where p.tree_id = p_tree_id and p.deleted_at is not null
    union all
    select 2, 'UNION', u.id, u.delete_op_id, u.partner_a_id, u.partner_b_id
    from app.unions as u
    where u.tree_id = p_tree_id and u.deleted_at is not null
    union all
    select 3, 'LINK', l.id, l.delete_op_id, l.parent_id, l.child_id
    from app.parent_child as l
    where l.tree_id = p_tree_id and l.deleted_at is not null
  )
  select
    o.id, o.created_at, app.trash_expires_at(o.created_at), f.display_name,
    o.restored_at is not null,
    i.item_type, i.id,
    a.id, a.first_name, a.last_name,
    b.id, b.first_name, b.last_name
  from item as i
  join app.delete_operations as o on o.id = i.delete_op_id
  join app.persons as a on a.id = i.person_id
  left join app.persons as b on b.id = i.other_id
  left join app.profiles as f on f.user_id = o.actor_user_id
  order by o.created_at desc, o.id, i.position, i.id;
$$;

-- 3. Përmbledhja para rikthimit. E kryen rikthimin e vërtetë dhe e zhbën
-- menjëherë, prandaj tregon saktësisht atë që do të bënte api.restore_operation().
create function api.restore_preview(p_tree_id uuid, p_operation_id uuid)
returns table (item_type text, item_id uuid, result text)
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  items jsonb;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'restore_operation');

  begin
    select jsonb_agg(to_jsonb(r)) into items
    from app.restore_items(p_tree_id, p_operation_id) as r;

    -- Gabimi zhbën çdo ndryshim të këtij blloku, edhe audit-in. Variabla mbetet.
    raise exception using errcode = 'UNDO1';
  exception
    when sqlstate 'UNDO1' then null;
  end;

  return query
  select r.item_type, r.item_id, r.result
  from jsonb_to_recordset(items) as r (item_type text, item_id uuid, result text);
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

alter function app.trash_expires_at(timestamptz) owner to app_owner;
alter function api.trash(uuid) owner to app_owner;
alter function api.restore_preview(uuid, uuid) owner to app_owner;

grant execute on function app.trash_expires_at(timestamptz) to authenticated;
grant execute on function api.trash(uuid) to authenticated;
grant execute on function api.restore_preview(uuid, uuid) to authenticated;

-- 4. Leximi, vetëm për kolonat që i duhen koshit
grant select (id, tree_id, actor_user_id, created_at, restored_at)
  on app.delete_operations to authenticated;
grant select (delete_op_id) on app.persons to authenticated;
grant select (delete_op_id) on app.unions to authenticated;
grant select (delete_op_id) on app.parent_child to authenticated;
