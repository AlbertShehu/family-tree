-- Maskimi i bashkimeve dhe i lidhjeve (Hapi 4, seksioni 7, K-AR-3).
-- Kush është plotësisht i dukshëm e vendos vetëm app.visible_person().
-- SECURITY INVOKER: RLS vendos cilët rreshta duken, këto funksione cilat fusha.
-- Rreshtat në kosh nuk kthehen, as ata të një personi në kosh.

-- 1. Bashkimet e një trungu. Viewer-i e sheh llojin vetëm kur të dy partnerët
-- janë plotësisht të dukshëm.
create function app.visible_union(p_tree_id uuid)
returns table (
  id uuid,
  tree_id uuid,
  partner_a_id uuid,
  partner_b_id uuid,
  type text,
  -- Vetëm për Owner-in
  version integer,
  -- Lloji është i fshehur. Kjo dallohet nga UNKNOWN, që do të thotë i panjohur.
  is_masked boolean
)
language sql
stable
set search_path = ''
as $$
  with person as materialized (
    select p.id, p.is_masked from app.visible_person(p_tree_id) as p
  ),
  decided as (
    select
      u.*,
      a.is_masked or b.is_masked as is_masked,
      p_tree_id in (select app.my_owned_tree_ids()) as is_owner
    from (
      select u.id, u.tree_id, u.partner_a_id, u.partner_b_id, u.type, u.version
      from app.unions as u
      where u.tree_id = p_tree_id and u.deleted_at is null
    ) as u
    join person as a on a.id = u.partner_a_id
    join person as b on b.id = u.partner_b_id
  )
  select
    d.id,
    d.tree_id,
    d.partner_a_id,
    d.partner_b_id,
    case when not d.is_masked then d.type end,
    case when d.is_owner then d.version end,
    d.is_masked
  from decided as d;
$$;

-- 2. Lidhjet e një trungu. Viewer-i e sheh gjithmonë që lidhja ekziston, por
-- llojin, sigurinë dhe bashkimin vetëm kur prindi dhe fëmija janë plotësisht
-- të dukshëm.
create function app.visible_link(p_tree_id uuid)
returns table (
  id uuid,
  tree_id uuid,
  parent_id uuid,
  child_id uuid,
  type text,
  certainty text,
  -- Bosh kur nuk ka bashkim, ose kur is_masked tregon që është i fshehur
  union_id uuid,
  -- Vetëm për Owner-in
  version integer,
  is_masked boolean
)
language sql
stable
set search_path = ''
as $$
  with person as materialized (
    select p.id, p.is_masked from app.visible_person(p_tree_id) as p
  ),
  decided as (
    select
      l.*,
      parent.is_masked or child.is_masked as is_masked,
      p_tree_id in (select app.my_owned_tree_ids()) as is_owner
    from (
      select
        l.id, l.tree_id, l.parent_id, l.child_id, l.type, l.certainty, l.version,
        l.union_id,
        -- RLS ia fsheh Viewer-it një bashkim në kosh, prandaj u.id mund të mungojë
        u.id is not null and u.deleted_at is null as is_union_active
      from app.parent_child as l
      left join app.unions as u on u.tree_id = l.tree_id and u.id = l.union_id
      where l.tree_id = p_tree_id and l.deleted_at is null
    ) as l
    join person as parent on parent.id = l.parent_id
    join person as child on child.id = l.child_id
  )
  select
    d.id,
    d.tree_id,
    d.parent_id,
    d.child_id,
    case when not d.is_masked then d.type end,
    case when not d.is_masked then d.certainty end,
    -- Owner-i e merr edhe një bashkim në kosh. Përndryshe një ruajtje e lidhjes
    -- do ta humbte grupimin që duhet të kthehet bashkë me partnerin.
    case when d.is_owner or (not d.is_masked and d.is_union_active) then d.union_id end,
    case when d.is_owner then d.version end,
    d.is_masked
  from decided as d;
$$;

alter function app.visible_union(uuid) owner to app_owner;
alter function app.visible_link(uuid) owner to app_owner;

grant execute on function app.visible_union(uuid) to authenticated;
grant execute on function app.visible_link(uuid) to authenticated;

-- 3. Leximi, vetëm për kolonat që u duhen funksioneve dhe RLS-së.
-- Skema app nuk ekspozohet, prandaj tabelat nuk arrihen nga API-ja.
grant select (id, tree_id, partner_a_id, partner_b_id, type, version, deleted_at)
  on app.unions to authenticated;

grant select (
  id, tree_id, parent_id, child_id, type, certainty, union_id, version, deleted_at
) on app.parent_child to authenticated;
