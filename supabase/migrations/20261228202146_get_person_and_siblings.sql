-- Profili dhe vëllezërit (FR-23, FR-33, SEC-34, Hapi 4, "Leximet").

-- 1. Profili me prindërit, fëmijët dhe partnerët. Bosh kur personi nuk
-- ekziston, është në kosh ose përdoruesi nuk është anëtar.
-- Renditja përdor vetëm emrin, që duket gjithmonë.
create function api.get_person(p_tree_id uuid, p_person_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  with link as materialized (
    select * from app.visible_link(p_tree_id, array[p_person_id])
  ),
  couple as materialized (
    select * from app.visible_union(p_tree_id, array[p_person_id])
  ),
  relative as (
    select 'parents' as relation, l.parent_id as person_id, to_jsonb(l) as connection
    from link as l
    where l.child_id = p_person_id
    union all
    select 'children', l.child_id, to_jsonb(l)
    from link as l
    where l.parent_id = p_person_id
    union all
    select
      'partners',
      case when c.partner_a_id = p_person_id then c.partner_b_id else c.partner_a_id end,
      to_jsonb(c)
    from couple as c
  ),
  visible as materialized (
    select *
    from app.visible_person(
      p_tree_id, array(select r.person_id from relative as r) || p_person_id
    )
  ),
  listed as (
    select
      r.relation,
      jsonb_agg(
        jsonb_build_object(
          'person', jsonb_build_object(
            'id', v.id,
            'first_name', v.first_name,
            'last_name', v.last_name,
            'gender', v.gender,
            'birth_year', v.birth_year,
            'death_year', v.death_year,
            'is_masked', v.is_masked
          ),
          'connection', r.connection
        )
        order by v.first_name, v.last_name, v.id
      ) as items
    from relative as r
    join visible as v on v.id = r.person_id
    group by r.relation
  )
  select jsonb_build_object(
    'person', to_jsonb(v),
    'parents', coalesce((select items from listed where relation = 'parents'), '[]'),
    'children', coalesce((select items from listed where relation = 'children'), '[]'),
    'partners', coalesce((select items from listed where relation = 'partners'), '[]')
  )
  from visible as v
  where v.id = p_person_id;
$$;

-- 2. Vëllezërit dhe motrat. Llogariten vetëm nga ajo që sheh përdoruesi,
-- prandaj lista nuk zbulon llojin e një lidhjeje të fshehur.
create function api.siblings(p_tree_id uuid, p_person_id uuid)
returns table (
  person_id uuid,
  first_name text,
  last_name text,
  gender text,
  birth_year integer,
  death_year integer,
  is_masked boolean,
  -- CONFIRMED: sipas FR-23. SHARED_PARENT: prind i përbashkët, por një lidhje
  -- është e fshehur dhe vëllazëria nuk mund të konfirmohet.
  relation text
)
language sql
stable
set search_path = ''
as $$
  with own as materialized (
    select l.parent_id, l.is_masked, l.type, l.certainty
    from app.visible_link(p_tree_id, array[p_person_id]) as l
    where l.child_id = p_person_id
  ),
  other as materialized (
    select l.parent_id, l.child_id, l.is_masked, l.type, l.certainty
    from app.visible_link(p_tree_id, array(select o.parent_id from own as o)) as l
    where l.child_id <> p_person_id
  ),
  -- Një lidhje e dukshme që nuk plotëson FR-23 nuk krijon vëllazëri
  matched as (
    select t.child_id, bool_or(not (o.is_masked or t.is_masked)) as is_confirmed
    from own as o
    join other as t on t.parent_id = o.parent_id
    where (
        o.is_masked
        or (o.type in ('GENETIC', 'GESTATIONAL', 'ADOPTIVE') and o.certainty = 'CONFIRMED')
      )
      and (
        t.is_masked
        or (t.type in ('GENETIC', 'GESTATIONAL', 'ADOPTIVE') and t.certainty = 'CONFIRMED')
      )
    group by t.child_id
  )
  select
    v.id, v.first_name, v.last_name, v.gender, v.birth_year, v.death_year, v.is_masked,
    case when m.is_confirmed then 'CONFIRMED' else 'SHARED_PARENT' end
  from matched as m
  join app.visible_person(
    p_tree_id, array(select x.child_id from matched as x)
  ) as v on v.id = m.child_id
  order by v.birth_year nulls last, v.first_name, v.last_name, v.id;
$$;

alter function api.get_person(uuid, uuid) owner to app_owner;
alter function api.siblings(uuid, uuid) owner to app_owner;

grant execute on function api.get_person(uuid, uuid) to authenticated;
grant execute on function api.siblings(uuid, uuid) to authenticated;
