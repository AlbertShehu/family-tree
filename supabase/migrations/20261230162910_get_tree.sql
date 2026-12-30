-- Pjesa e trungut rreth një personi (FR-30, FR-32, FR-34, Hapi 4, "Leximet").
-- Trungu ngarkohet gradualisht: faqja thërret përsëri funksionin nga një person
-- që ka ende të afërm për të ngarkuar.

-- Çdo hap shton prindërit dhe fëmijët e personave të hapit të mëparshëm, bashkë me
-- partnerët e tyre. Bosh kur personi nuk ekziston, është në kosh ose përdoruesi
-- nuk është anëtar. SECURITY INVOKER: lexon vetëm përmes funksioneve të maskimit.
create function api.get_tree(p_tree_id uuid, p_person_id uuid, p_steps integer default 3)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  max_persons constant integer := 500;
  steps constant integer := least(greatest(coalesce(p_steps, 3), 1), 10);
  -- Personat e gjetur dhe brezi i secilit ndaj personit të zgjedhur, në të njëjtën renditje
  ids uuid[];
  generations integer[];
  newest uuid[];
  added_ids uuid[];
  added_generations integer[];
  result jsonb;
begin
  select array[p.id], array[0], array[p.id] into ids, generations, newest
  from app.visible_person(p_tree_id, array[p_person_id]) as p;

  if ids is null then
    return null;
  end if;

  -- Partnerët e personit të zgjedhur janë në të njëjtin brez me të
  for step in 0 .. steps loop
    if step > 0 then
      select array_agg(n.id order by n.id), array_agg(n.generation order by n.id)
      into added_ids, added_generations
      from (
        -- Kush arrihet nga disa degë shfaqet një herë, me brezin e degës më të shkurtër
        select distinct on (c.id) c.id, c.generation
        from (
          select
            case when k.id = l.child_id then l.parent_id else l.child_id end as id,
            case when k.id = l.child_id then k.generation - 1 else k.generation + 1 end
              as generation
          from app.visible_link(p_tree_id, newest) as l
          join unnest(ids, generations) as k (id, generation)
            on k.id in (l.parent_id, l.child_id)
          where k.id = any (newest)
        ) as c
        where c.id <> all (ids)
        order by c.id, abs(c.generation), c.generation
        limit max_persons - cardinality(ids)
      ) as n;

      exit when added_ids is null;
      ids := ids || added_ids;
      generations := generations || added_generations;
      newest := added_ids;
    end if;

    select array_agg(n.id order by n.id), array_agg(n.generation order by n.id)
    into added_ids, added_generations
    from (
      select distinct on (c.id) c.id, c.generation
      from (
        select
          case when k.id = u.partner_a_id then u.partner_b_id else u.partner_a_id end as id,
          k.generation
        from app.visible_union(p_tree_id, newest) as u
        join unnest(ids, generations) as k (id, generation)
          on k.id in (u.partner_a_id, u.partner_b_id)
        where k.id = any (newest)
      ) as c
      where c.id <> all (ids)
      order by c.id, abs(c.generation), c.generation
      limit max_persons - cardinality(ids)
    ) as n;

    if added_ids is not null then
      ids := ids || added_ids;
      generations := generations || added_generations;
      newest := newest || added_ids;
    end if;
  end loop;

  with link as materialized (
    select * from app.visible_link(p_tree_id, ids)
  ),
  couple as materialized (
    select * from app.visible_union(p_tree_id, ids)
  ),
  -- Kush ka të afërm që nuk janë në këtë përgjigje. Llogaritet vetëm nga lidhjet
  -- që sheh përdoruesi, prandaj nuk tregon prindër të fshehur.
  more as (
    select
      o.id,
      bool_or(o.relation = 'parent') as parents,
      bool_or(o.relation = 'child') as children,
      bool_or(o.relation = 'partner') as partners
    from (
      select l.child_id as id, 'parent' as relation from link as l where l.parent_id <> all (ids)
      union all
      select l.parent_id, 'child' from link as l where l.child_id <> all (ids)
      union all
      select c.partner_a_id, 'partner' from couple as c where c.partner_b_id <> all (ids)
      union all
      select c.partner_b_id, 'partner' from couple as c where c.partner_a_id <> all (ids)
    ) as o
    group by o.id
  )
  select jsonb_build_object(
    'persons', (
      select jsonb_agg(
        jsonb_build_object(
          'id', p.id,
          'first_name', p.first_name,
          'last_name', p.last_name,
          'gender', p.gender,
          'birth_year', p.birth_year,
          'death_year', p.death_year,
          'is_masked', p.is_masked,
          'are_parents_hidden', p.are_parents_hidden,
          'generation', k.generation,
          'has_more_parents', coalesce(m.parents, false),
          'has_more_children', coalesce(m.children, false),
          'has_more_partners', coalesce(m.partners, false)
        )
        order by k.generation, p.first_name, p.last_name, p.id
      )
      from app.visible_person(p_tree_id, ids) as p
      join unnest(ids, generations) as k (id, generation) on k.id = p.id
      left join more as m on m.id = p.id
    ),
    'links', (
      select coalesce(jsonb_agg(to_jsonb(l) - 'tree_id' order by l.id), '[]')
      from link as l
      where l.parent_id = any (ids) and l.child_id = any (ids)
    ),
    'unions', (
      select coalesce(jsonb_agg(to_jsonb(c) - 'tree_id' order by c.id), '[]')
      from couple as c
      where c.partner_a_id = any (ids) and c.partner_b_id = any (ids)
    )
  )
  into result;

  return result;
end;
$$;

alter function api.get_tree(uuid, uuid, integer) owner to app_owner;
grant execute on function api.get_tree(uuid, uuid, integer) to authenticated;
