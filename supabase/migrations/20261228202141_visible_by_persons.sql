-- Maskimi i vetëm disa personave (K-AR-3, SEC-34, Hapi 4, "Leximet").
-- Një profil nuk duhet ta maskojë gjithë trungun.

drop function app.visible_link(uuid);
drop function app.visible_union(uuid);
drop function app.visible_person(uuid, uuid);

-- 1. Kthen personat e kërkuar, ose gjithë trungun kur p_person_ids mungon.
-- Rregullat e maskimit janë të njëjta si më parë.
create function app.visible_person(p_tree_id uuid, p_person_ids uuid[] default null)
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
  is_masked boolean
)
language sql
stable
set search_path = ''
as $$
  with me as (
    -- Roli lexohet nga anëtarësia, kurrë nga një parametër
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  person as (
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
    where p.tree_id = p_tree_id
      and (p_person_ids is null or p.id = any (p_person_ids))
      and p.deleted_at is null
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
    not d.sees_full
  from decided as d;
$$;

-- 2. Bashkimet e personave të kërkuar, ose të gjithë trungut. Viewer-i e sheh
-- llojin vetëm kur të dy partnerët janë plotësisht të dukshëm.
create function app.visible_union(p_tree_id uuid, p_person_ids uuid[] default null)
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
  with me as (
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  item as materialized (
    select u.id, u.tree_id, u.partner_a_id, u.partner_b_id, u.type, u.version
    from app.unions as u
    where u.tree_id = p_tree_id
      and u.deleted_at is null
      and (
        p_person_ids is null
        or u.partner_a_id = any (p_person_ids)
        or u.partner_b_id = any (p_person_ids)
      )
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

-- 3. Lidhjet e personave të kërkuar, ose të gjithë trungut. Viewer-i e sheh
-- gjithmonë që lidhja ekziston, por llojin dhe sigurinë vetëm kur prindi dhe
-- fëmija janë plotësisht të dukshëm. Për bashkimin duhet edhe partneri tjetër.
create function app.visible_link(p_tree_id uuid, p_person_ids uuid[] default null)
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
  with me as (
    select p_tree_id in (select app.my_owned_tree_ids()) as is_owner
  ),
  item as materialized (
    select
      l.id, l.tree_id, l.parent_id, l.child_id, l.type, l.certainty, l.union_id, l.version
    from app.parent_child as l
    where l.tree_id = p_tree_id
      and l.deleted_at is null
      and (
        p_person_ids is null
        or l.parent_id = any (p_person_ids)
        or l.child_id = any (p_person_ids)
      )
  ),
  -- Bashkimet aktive të çdo prindi, me partnerin tjetër
  couple as materialized (
    select u.id, u.partner_a_id as parent_id, u.partner_b_id as partner_id
    from app.unions as u
    where u.tree_id = p_tree_id and u.deleted_at is null
      and u.partner_a_id in (select i.parent_id from item as i)
    union all
    select u.id, u.partner_b_id, u.partner_a_id
    from app.unions as u
    where u.tree_id = p_tree_id and u.deleted_at is null
      and u.partner_b_id in (select i.parent_id from item as i)
  ),
  person as materialized (
    select p.id, p.is_masked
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

alter function app.visible_person(uuid, uuid[]) owner to app_owner;
alter function app.visible_union(uuid, uuid[]) owner to app_owner;
alter function app.visible_link(uuid, uuid[]) owner to app_owner;

grant execute on function app.visible_person(uuid, uuid[]) to authenticated;
grant execute on function app.visible_union(uuid, uuid[]) to authenticated;
grant execute on function app.visible_link(uuid, uuid[]) to authenticated;
