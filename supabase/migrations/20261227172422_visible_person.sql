-- Maskimi i personave (A-13, A-14, AR-07, K-AR-3, SEC-34, SEC-35).
-- Çdo lexim i personave kalon nga app.visible_person(). Një test i katalogut
-- kontrollon që asnjë funksion tjetër leximi të mos i prekë tabelat direkt.

-- 1. Kthen një person, ose gjithë trungun kur p_person_id mungon.
-- SECURITY INVOKER: RLS vendos cilët rreshta duken, ky funksion cilat fusha.
-- Personat në kosh nuk i kthen.
create function app.visible_person(p_tree_id uuid, p_person_id uuid default null)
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
      and (p_person_id is null or p.id = p_person_id)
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

alter function app.visible_person(uuid, uuid) owner to app_owner;

grant execute on function app.visible_person(uuid, uuid) to authenticated;
grant execute on function app.is_certainly_adult(integer, integer, integer, boolean, date)
  to authenticated;

-- 2. Leximi, vetëm për kolonat që i duhen funksionit dhe RLS-së.
-- Skema app nuk ekspozohet, prandaj tabelat nuk arrihen nga API-ja.
grant select (
  id, tree_id, first_name, last_name, birth_last_name, father_name, llagap,
  gender, life_status,
  birth_year, birth_month, birth_day, birth_approximate, birth_place,
  death_year, death_month, death_day, death_approximate,
  biography, personal_history, notes,
  restricted_by_owner, restricted_by_operator, deleted_at, version
) on app.persons to authenticated;

grant select (tree_id, person_id, name) on app.person_name_variants to authenticated;
