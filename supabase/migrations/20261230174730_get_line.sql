-- Linja mashkullore dhe femërore e një personi (FR-31, FR-32, Hapi 4, "Leximet").

-- p_line është MALE ose FEMALE. Lart ndiqen vetëm prindërit e gjinisë së linjës.
-- Poshtë shfaqen të gjithë fëmijët, por linja vazhdon vetëm te ata të asaj gjinie.
-- Gjinitë OTHER, UNKNOWN dhe një gjini e fshehur përfshihen vetëm me
-- p_include_other_genders.
--
-- Filtrat vlejnë vetëm për lidhjet e dukshme. Një lidhje e maskuar shfaqet me çdo
-- filtër, përndryshe mungesa e saj do ta tregonte llojin.
--
-- Bosh kur personi nuk ekziston, është në kosh, përdoruesi nuk është anëtar ose
-- p_line ka vlerë tjetër. SECURITY INVOKER: lexon vetëm përmes funksioneve të maskimit.
create function api.get_line(
  p_tree_id uuid,
  p_person_id uuid,
  p_line text,
  p_generations integer default 10,
  p_types text[] default array['GENETIC', 'GESTATIONAL', 'ADOPTIVE'],
  p_certainties text[] default array['CONFIRMED'],
  p_include_other_genders boolean default false
)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  max_persons constant integer := 500;
  last_generation constant integer := least(greatest(coalesce(p_generations, 10), 1), 30);
  -- Personat e gjetur, brezi i secilit dhe a vazhdon linja përmes tij, në të njëjtën renditje
  ids uuid[];
  generations integer[];
  carries boolean[];
  newest uuid[];
  -- Çifte: nga cili person arrihet cili
  from_ids uuid[];
  to_ids uuid[];
  to_carries boolean[];
  -- Kush ka të afërm të linjës që nuk janë në këtë përgjigje
  more_parents uuid[] := '{}';
  more_children uuid[] := '{}';
  missing uuid[];
  direction integer;
  result jsonb;
begin
  if p_line is null or p_line not in ('MALE', 'FEMALE') then
    return null;
  end if;

  select
    array[p.id], array[0],
    array[
      coalesce(p.gender, 'UNKNOWN') = p_line
      or (p_include_other_genders is true and coalesce(p.gender, 'UNKNOWN') not in ('MALE', 'FEMALE'))
    ]
  into ids, generations, carries
  from app.visible_person(p_tree_id, array[p_person_id]) as p;

  if ids is null then
    return null;
  end if;

  -- Së pari lart (-1), pastaj poshtë (1). Lart niset edhe një person i gjinisë tjetër,
  -- p.sh. një vajzë te linja e babait. Poshtë linja nuk kalon përmes saj.
  foreach direction in array array[-1, 1] loop
    newest := case when direction = -1 or carries[1] then array[p_person_id] else '{}' end;

    -- Një brez më shumë se i fundit, vetëm për të parë nëse ka ende persona
    for step in 1 .. last_generation + 1 loop
      exit when cardinality(newest) = 0;

      with link as materialized (
        select
          case when direction = -1 then l.child_id else l.parent_id end as from_id,
          case when direction = -1 then l.parent_id else l.child_id end as to_id
        from app.visible_link(p_tree_id, newest) as l
        where l.is_masked
          or (l.type = any (p_types) and l.certainty = any (p_certainties))
      )
      select
        coalesce(array_agg(n.from_id), '{}'),
        coalesce(array_agg(n.to_id), '{}'),
        coalesce(array_agg(n.is_carrying), '{}')
      into from_ids, to_ids, to_carries
      from (
        select
          l.from_id, l.to_id,
          coalesce(p.gender, 'UNKNOWN') = p_line or (
            p_include_other_genders is true
            and coalesce(p.gender, 'UNKNOWN') not in ('MALE', 'FEMALE')
          ) as is_carrying
        from link as l
        join app.visible_person(p_tree_id, array(select x.to_id from link as x)) as p
          on p.id = l.to_id
        where l.from_id = any (newest)
      ) as n
      where direction = 1 or n.is_carrying;

      -- Kush arrihet nga disa degë shfaqet një herë
      select
        coalesce(array_agg(n.id order by n.id), '{}'),
        ids || coalesce(array_agg(n.id order by n.id), '{}'),
        generations || coalesce(array_agg(direction * step order by n.id), '{}'),
        carries || coalesce(array_agg(n.is_carrying order by n.id), '{}')
      into newest, ids, generations, carries
      from (
        select distinct c.id, c.is_carrying
        from unnest(to_ids, to_carries) as c (id, is_carrying)
        where c.id <> all (ids)
        order by c.id
        limit case when step <= last_generation then max_persons - cardinality(ids) else 0 end
      ) as n;

      select coalesce(array_agg(distinct c.from_id), '{}') into missing
      from unnest(from_ids, to_ids) as c (from_id, to_id)
      where c.to_id <> all (ids);

      if direction = -1 then
        more_parents := more_parents || missing;
      else
        more_children := more_children || missing;
      end if;

      -- Linja vazhdon vetëm te bartësit e saj
      select coalesce(array_agg(k.id), '{}') into newest
      from unnest(ids, carries) as k (id, is_carrying)
      where k.is_carrying and k.id = any (newest);
    end loop;
  end loop;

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
          'carries_line', k.is_carrying,
          'has_more_parents', p.id = any (more_parents),
          'has_more_children', p.id = any (more_children)
        )
        order by k.generation, p.first_name, p.last_name, p.id
      )
      from app.visible_person(p_tree_id, ids) as p
      join unnest(ids, generations, carries) as k (id, generation, is_carrying) on k.id = p.id
    ),
    -- Vetëm lidhjet e linjës: prindi është bartës dhe lidhja kalon filtrat
    'links', (
      select coalesce(jsonb_agg(to_jsonb(l) - 'tree_id' order by l.id), '[]')
      from app.visible_link(p_tree_id, ids) as l
      join unnest(ids, carries) as k (id, is_carrying) on k.id = l.parent_id
      where k.is_carrying
        and l.child_id = any (ids)
        and (l.is_masked or (l.type = any (p_types) and l.certainty = any (p_certainties)))
    )
  )
  into result;

  return result;
end;
$$;

alter function api.get_line(uuid, uuid, text, integer, text[], text[], boolean)
  owner to app_owner;
grant execute on function api.get_line(uuid, uuid, text, integer, text[], text[], boolean)
  to authenticated;
