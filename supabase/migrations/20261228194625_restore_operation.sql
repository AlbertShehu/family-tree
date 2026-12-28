-- Rikthimi nga koshi (FR-92, FR-93, K-10, Hapi 4, seksioni 7).
--
-- Një lidhje ose një bashkim "pret" kur është në kosh, por operacioni i tij
-- është rikthyer tashmë (restored_at). Kthehet vetë kur rikthehet personi
-- tjetër. Çka është fshirë veçmas nuk kthehet pa u kërkuar.

-- 1. Rikthen elementet dhe tregon çfarë ndodhi me secilin:
--   RESTORED    u kthye
--   WAITING     pret, sepse personi tjetër është ende në kosh
--   RESTRICTED  një person është i kufizuar nga operatori
--   DUPLICATE   ekziston tashmë një lidhje ose një bashkim i njëjtë
--   CYCLE       lidhja do të mbyllte një cikël
-- Thirret me trungun e bllokuar, pas kontrollit të rolit.
create function app.restore_items(p_tree_id uuid, p_operation_id uuid)
returns table (item_type text, item_id uuid, result text)
language plpgsql
set search_path = ''
as $$
declare
  restored_person app.persons;
  union_ids uuid[];
  link_ids uuid[];
  one_union app.unions;
  one_link app.parent_child;
begin
  if not exists (
    select 1 from app.delete_operations as o
    where o.tree_id = p_tree_id and o.id = p_operation_id and o.purged_at is null
  ) then
    raise exception 'operation_not_found';
  end if;

  -- Bosh kur operacioni ka vetëm një lidhje ose një bashkim, ose kur personi
  -- është kthyer më parë dhe provohen përsëri vetëm lidhjet e mbetura
  select * into restored_person
  from app.persons as p
  where p.tree_id = p_tree_id and p.delete_op_id = p_operation_id;

  -- Elementet e këtij operacioni, dhe ato që e presin këtë person
  union_ids := array(
    select u.id
    from app.unions as u
    join app.delete_operations as o on o.id = u.delete_op_id
    where u.tree_id = p_tree_id
      and (
        o.id = p_operation_id
        or (
          o.restored_at is not null
          and restored_person.id in (u.partner_a_id, u.partner_b_id)
        )
      )
  );
  link_ids := array(
    select l.id
    from app.parent_child as l
    join app.delete_operations as o on o.id = l.delete_op_id
    where l.tree_id = p_tree_id
      and (
        o.id = p_operation_id
        or (
          o.restored_at is not null
          and restored_person.id in (l.parent_id, l.child_id)
        )
      )
  );

  if restored_person.id is null and union_ids = '{}' and link_ids = '{}' then
    raise exception 'operation_restored';
  end if;

  -- Të gjithë personat e prekur bllokohen bashkë, sipas ID-së (K-AR-2)
  perform 1
  from app.persons as p
  where p.id = restored_person.id
    or p.id in (
      select unnest(array[u.partner_a_id, u.partner_b_id])
      from app.unions as u
      where u.id = any (union_ids)
      union all
      select unnest(array[l.parent_id, l.child_id])
      from app.parent_child as l
      where l.id = any (link_ids)
    )
  order by p.id
  for update;

  if restored_person.id is not null then
    -- Lexohet përsëri pas bllokimit. Për Owner-in ky person është vetëm për lexim (SEC-35).
    if exists (
      select 1 from app.persons as p
      where p.id = restored_person.id and p.restricted_by_operator
    ) then
      raise exception 'person_restricted';
    end if;

    update app.persons as p
    set deleted_at = null, delete_op_id = null, updated_by = app.current_user_id()
    where p.id = restored_person.id;

    return query select 'PERSON', restored_person.id, 'RESTORED';
  end if;

  -- Që nga ky moment, çka mbetet në kosh pret. Afati 90-ditor llogaritet nga
  -- created_at, prandaj një provë e re nuk e rinis.
  update app.delete_operations as o
  set restored_at = coalesce(o.restored_at, now())
  where o.id = p_operation_id;

  -- Bashkimet para lidhjeve (K-AR-2)
  for one_union in
    select * from app.unions as u where u.id = any (union_ids) order by u.id
  loop
    item_type := 'UNION';
    item_id := one_union.id;
    result := app.person_pair_state(one_union.partner_a_id, one_union.partner_b_id);

    if result is null and exists (
      select 1 from app.unions as u
      where u.tree_id = p_tree_id
        and u.partner_a_id = one_union.partner_a_id
        and u.partner_b_id = one_union.partner_b_id
        and u.deleted_at is null
    ) then
      result := 'DUPLICATE';
    end if;

    if result is null then
      update app.unions as u
      set deleted_at = null, delete_op_id = null, updated_by = app.current_user_id()
      where u.id = one_union.id;
      result := 'RESTORED';
    end if;

    return next;
  end loop;

  -- Një nga një: çdo lidhje kontrollohet edhe kundrejt atyre që sapo u kthyen
  for one_link in
    select * from app.parent_child as l where l.id = any (link_ids) order by l.id
  loop
    item_type := 'LINK';
    item_id := one_link.id;
    result := app.person_pair_state(one_link.parent_id, one_link.child_id);

    if result is null and exists (
      select 1 from app.parent_child as l
      where l.tree_id = p_tree_id
        and l.parent_id = one_link.parent_id
        and l.child_id = one_link.child_id
        and l.deleted_at is null
    ) then
      result := 'DUPLICATE';
    end if;

    if result is null and app.is_ancestor(p_tree_id, one_link.child_id, one_link.parent_id) then
      result := 'CYCLE';
    end if;

    if result is null then
      update app.parent_child as l
      set
        deleted_at = null,
        delete_op_id = null,
        union_id = app.union_after_restore(l.union_id),
        updated_by = app.current_user_id()
      where l.id = one_link.id;
      result := 'RESTORED';
    end if;

    return next;
  end loop;
end;
$$;

-- 2. Ndihmësit

-- A lejojnë dy personat një lidhje mes tyre? Bosh do të thotë po.
create function app.person_pair_state(p_person_1_id uuid, p_person_2_id uuid)
returns text
language sql
stable
set search_path = ''
as $$
  select case
    when bool_or(p.deleted_at is not null) then 'WAITING'
    when bool_or(p.restricted_by_operator) then 'RESTRICTED'
  end
  from app.persons as p
  where p.id in (p_person_1_id, p_person_2_id);
$$;

-- Një bashkim i fshirë veçmas me delete_union e humb grupimin përfundimisht.
-- Një bashkim që shkoi në kosh bashkë me një person e ruan, sepse do të kthehet.
create function app.union_after_restore(p_union_id uuid)
returns uuid
language sql
stable
set search_path = ''
as $$
  select u.id
  from app.unions as u
  left join app.delete_operations as o on o.id = u.delete_op_id
  where u.id = p_union_id
    and (
      u.deleted_at is null
      or o.restored_at is not null
      or exists (select 1 from app.persons as p where p.delete_op_id = o.id)
    );
$$;

-- 3. Rikthimi i një operacioni. Kthen një rresht për çdo element.
create function api.restore_operation(p_tree_id uuid, p_operation_id uuid)
returns table (item_type text, item_id uuid, result text)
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
  perform app.require_writable(p_tree_id, 'restore_operation');

  return query select * from app.restore_items(p_tree_id, p_operation_id);
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

alter function app.restore_items(uuid, uuid) owner to app_owner;
alter function app.person_pair_state(uuid, uuid) owner to app_owner;
alter function app.union_after_restore(uuid) owner to app_owner;
alter function api.restore_operation(uuid, uuid) owner to app_owner;
grant execute on function api.restore_operation(uuid, uuid) to authenticated;
