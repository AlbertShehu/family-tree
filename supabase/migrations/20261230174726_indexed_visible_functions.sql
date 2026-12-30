-- Maskimi i pak personave përmes indekseve (P-11). Rregullat nuk ndryshojnë.
-- Kushti "p_person_ids is null or ..." e detyronte databazën ta lexonte gjithë
-- trungun edhe për një person. "wanted" gjen së pari ID-të: ose të gjitha, ose
-- vetëm të kërkuarat, me indeks.

-- 1. Personat
create or replace function app.visible_person(p_tree_id uuid, p_person_ids uuid[] default null)
returns table (
  id uuid,
  tree_id uuid,
  first_name text,
  last_name text,
  birth_last_name text,
  father_name text,
  llagap text,
  name_variants text[],
  gender text,
  life_status text,
  birth_year integer,
  birth_month integer,
  birth_day integer,
  birth_approximate boolean,
  birth_place text,
  death_year integer,
  death_month integer,
  death_day integer,
  death_approximate boolean,
  biography text,
  personal_history text,
  notes text,
  restricted_by_owner boolean,
  restricted_by_operator boolean,
  version integer,
  -- Vetëm për Owner-in: si e sheh Viewer-i këtë person
  viewer_access text,
  -- Për Viewer-in: disa të dhëna janë të fshehura, pa treguar arsyen
  is_masked boolean,
  -- Për Viewer-in: lidhjet me prindërit nuk shfaqen. Vlera varet vetëm nga
  -- kufizimi, jo nga numri i prindërve, që as mungesa e tyre të mos zbulohet.
  are_parents_hidden boolean
)
language sql
stable
set search_path = ''
as $$
  with me as materialized (
    -- Roli lexohet nga anëtarësia, kurrë nga një parametër
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  wanted as (
    select p.id from app.persons as p where p_person_ids is null and p.tree_id = p_tree_id
    union all
    select distinct unnest(p_person_ids)
  ),
  person as (
    select p.*
    from wanted as w
    -- "offset 0" e detyron kërkimin me indeks për çdo ID
    cross join lateral (
      select
        p.id, p.tree_id, p.first_name, p.last_name, p.birth_last_name,
        p.father_name, p.llagap, p.gender, p.life_status,
        p.birth_year, p.birth_month, p.birth_day, p.birth_approximate, p.birth_place,
        p.death_year, p.death_month, p.death_day, p.death_approximate,
        p.biography, p.personal_history, p.notes,
        p.restricted_by_owner, p.restricted_by_operator, p.version,
        case
          -- Kufizimi ka përparësi, edhe për të vdekurit
          when p.restricted_by_owner or p.restricted_by_operator then 'MINIMAL'
          when p.life_status = 'DECEASED' then 'FULL'
          -- ALIVE dhe UNKNOWN trajtohen njësoj
          when app.is_certainly_adult(
            p.birth_year, p.birth_month, p.birth_day, p.birth_approximate, current_date
          ) then 'PARTIAL'
          else 'MINIMAL'
        end as access
      from app.persons as p
      where p.tree_id = p_tree_id and p.id = w.id and p.deleted_at is null
      offset 0
    ) as p
  ),
  decided as (
    select
      person.*,
      me.is_owner,
      me.is_owner or person.access = 'FULL' as sees_full,
      me.is_owner or person.access in ('FULL', 'PARTIAL') as sees_partial
    from person
    cross join me
  )
  select
    d.id,
    d.tree_id,
    d.first_name,
    d.last_name,
    case when d.sees_full then d.birth_last_name end,
    case when d.sees_full then d.father_name end,
    case when d.sees_full then d.llagap end,
    case when d.sees_full then array(
      select v.name
      from app.person_name_variants as v
      where v.tree_id = d.tree_id and v.person_id = d.id
      order by v.name
    ) end,
    case when d.sees_partial then d.gender end,
    case when d.sees_full then d.life_status end,
    case when d.sees_partial then d.birth_year end,
    case when d.sees_full then d.birth_month end,
    case when d.sees_full then d.birth_day end,
    case when d.sees_partial then d.birth_approximate end,
    case when d.sees_full then d.birth_place end,
    case when d.sees_full then d.death_year end,
    case when d.sees_full then d.death_month end,
    case when d.sees_full then d.death_day end,
    case when d.sees_full then d.death_approximate end,
    case when d.sees_full then d.biography end,
    case when d.sees_full then d.personal_history end,
    -- Vetëm Owner-i, edhe për të vdekurit
    case when d.is_owner then d.notes end,
    case when d.is_owner then d.restricted_by_owner end,
    case when d.is_owner then d.restricted_by_operator end,
    case when d.is_owner then d.version end,
    case when d.is_owner then d.access end,
    not d.sees_full,
    not d.is_owner and (d.restricted_by_owner or d.restricted_by_operator)
  from decided as d;
$$;

-- 2. Bashkimet
create or replace function app.visible_union(p_tree_id uuid, p_person_ids uuid[] default null)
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
  with me as materialized (
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  wanted as (
    select u.id from app.unions as u where p_person_ids is null and u.tree_id = p_tree_id
    union
    select u.id
    from unnest(p_person_ids) as k (id)
    join app.unions as u
      on u.tree_id = p_tree_id and u.partner_a_id = k.id and u.deleted_at is null
    union
    select u.id
    from unnest(p_person_ids) as k (id)
    join app.unions as u on u.tree_id = p_tree_id and u.partner_b_id = k.id
  ),
  item as materialized (
    select u.*
    from wanted as w
    -- "offset 0" e detyron kërkimin me indeks për çdo ID
    cross join lateral (
      select u.id, u.tree_id, u.partner_a_id, u.partner_b_id, u.type, u.version
      from app.unions as u
      where u.tree_id = p_tree_id and u.id = w.id and u.deleted_at is null
      offset 0
    ) as u
  ),
  person as materialized (
    select p.id, p.is_masked
    from app.visible_person(
      p_tree_id,
      case when p_person_ids is not null then array(
        select i.partner_a_id from item as i
        union
        select i.partner_b_id from item as i
      ) end
    ) as p
  )
  select
    i.id,
    i.tree_id,
    i.partner_a_id,
    i.partner_b_id,
    case when not (a.is_masked or b.is_masked) then i.type end,
    case when me.is_owner then i.version end,
    a.is_masked or b.is_masked
  from item as i
  cross join me
  join person as a on a.id = i.partner_a_id
  join person as b on b.id = i.partner_b_id;
$$;

-- 3. Lidhjet
create or replace function app.visible_link(p_tree_id uuid, p_person_ids uuid[] default null)
returns table (
  id uuid,
  tree_id uuid,
  parent_id uuid,
  child_id uuid,
  type text,
  certainty text,
  -- Bosh kur nuk ka bashkim, ose kur is_union_masked tregon që mund të jetë i fshehur
  union_id uuid,
  -- Vetëm për Owner-in
  version integer,
  -- Lloji dhe siguria janë të fshehura
  is_masked boolean,
  -- Bashkimi mund të jetë i fshehur. Vlera varet nga bashkimet e prindit, jo nga
  -- kjo lidhje, që të mos tregojë cili fëmijë i përket një partneri të maskuar.
  is_union_masked boolean
)
language sql
stable
set search_path = ''
as $$
  with me as materialized (
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  wanted as (
    select l.id from app.parent_child as l where p_person_ids is null and l.tree_id = p_tree_id
    union
    select l.id
    from unnest(p_person_ids) as k (id)
    join app.parent_child as l
      on l.tree_id = p_tree_id and l.parent_id = k.id and l.deleted_at is null
    union
    select l.id
    from unnest(p_person_ids) as k (id)
    join app.parent_child as l on l.tree_id = p_tree_id and l.child_id = k.id
  ),
  item as materialized (
    select l.*
    from wanted as w
    -- "offset 0" e detyron kërkimin me indeks për çdo ID
    cross join lateral (
      select
        l.id, l.tree_id, l.parent_id, l.child_id, l.type, l.certainty, l.union_id, l.version
      from app.parent_child as l
      where l.tree_id = p_tree_id and l.id = w.id and l.deleted_at is null
      offset 0
    ) as l
  ),
  -- Bashkimet aktive të çdo prindi, me partnerin tjetër
  couple as materialized (
    select u.id, k.parent_id, u.partner_id
    from (select distinct i.parent_id from item as i) as k
    cross join lateral (
      select x.id, x.partner_b_id as partner_id
      from app.unions as x
      where x.tree_id = p_tree_id and x.partner_a_id = k.parent_id and x.deleted_at is null
      union all
      select x.id, x.partner_a_id
      from app.unions as x
      where x.tree_id = p_tree_id and x.partner_b_id = k.parent_id and x.deleted_at is null
      offset 0
    ) as u
  ),
  person as materialized (
    select p.id, p.is_masked, p.are_parents_hidden
    from app.visible_person(
      p_tree_id,
      case when p_person_ids is not null then array(
        select i.parent_id from item as i
        union
        select i.child_id from item as i
        union
        select c.partner_id from couple as c
      ) end
    ) as p
  ),
  hidden_couple as (
    select distinct c.parent_id
    from couple as c
    join person as p on p.id = c.partner_id
    where p.is_masked
  ),
  decided as (
    select
      i.*,
      me.is_owner,
      parent.is_masked or child.is_masked as is_masked,
      partner.id is not null and not partner.is_masked as is_union_visible,
      h.parent_id is not null as has_hidden_couple
    from item as i
    cross join me
    join person as parent on parent.id = i.parent_id
    join person as child on child.id = i.child_id
    left join couple as c on c.id = i.union_id and c.parent_id = i.parent_id
    left join person as partner on partner.id = c.partner_id
    left join hidden_couple as h on h.parent_id = i.parent_id
    where not child.are_parents_hidden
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
    case when d.is_owner or (not d.is_masked and d.is_union_visible) then d.union_id end,
    case when d.is_owner then d.version end,
    d.is_masked,
    d.is_masked or (d.has_hidden_couple and not d.is_union_visible)
  from decided as d;
$$;
