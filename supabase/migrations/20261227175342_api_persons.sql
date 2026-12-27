-- Krijimi dhe ndryshimi i personave (FR-10 deri FR-12, FR-18, A-10, A-11, D-07).

-- 1. Ndihmësit

-- Heq hapësirat në fillim dhe në fund. Një tekst bosh bëhet mungesë vlere.
create function app.clean_text(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(regexp_replace(p_value, '^\s+|\s+$', '', 'g'), '');
$$;

-- Lista e varianteve: pa hapësira, pa vlera bosh, pa dyfishime dhe e renditur.
create function app.clean_name_variants(p_names text[])
returns text[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  cleaned text[] := array(
    select distinct app.clean_text(n) as name
    from unnest(p_names) as n
    where app.clean_text(n) is not null
    order by name
  );
begin
  if cardinality(cleaned) > 20 then
    raise exception 'too_many_variants';
  end if;

  if exists (select 1 from unnest(cleaned) as n where char_length(n) > 100) then
    raise exception 'invalid_person_name';
  end if;

  return cleaned;
end;
$$;

-- Bllokim i përbashkët: disa Owner punojnë njëkohësisht te personat, por
-- trungu dhe anëtarësia nuk ndryshojnë ndërkohë (AR-05).
create function app.lock_tree_shared(p_tree_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform 1 from app.trees where id = p_tree_id for share;
end;
$$;

-- Refuzon datat në të ardhmen. Një ditë tolerancë, sepse databaza punon me
-- orën UTC. Thirret pas ruajtjes, kur CHECK-et e kanë pranuar datën.
create function app.require_past_date(p_year integer, p_month integer, p_day integer)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if make_date(p_year, coalesce(p_month, 1), coalesce(p_day, 1)) > current_date + 1 then
    raise exception 'invalid_person_date';
  end if;
end;
$$;

-- Rregullat e vlerave jetojnë vetëm te CHECK-et e app.persons. Këtu emri i
-- rregullit të shkelur kthehet në një kod gabimi për faqen.
create function app.raise_person_error(p_constraint text)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_constraint in (
    'persons_name_required_check',
    'persons_first_name_check',
    'persons_last_name_check',
    'persons_birth_last_name_check',
    'persons_father_name_check',
    'persons_llagap_check'
  ) then
    raise exception 'invalid_person_name';
  end if;

  if p_constraint in (
    'persons_birth_date_check',
    'persons_death_date_check',
    'persons_death_status_check'
  ) then
    raise exception 'invalid_person_date';
  end if;

  raise exception 'invalid_person_data';
end;
$$;

-- 2. Krijimi. Kthen ID-në e personit të ri.
create function api.create_person(
  p_tree_id uuid,
  p_first_name text,
  p_last_name text,
  p_birth_last_name text,
  p_father_name text,
  p_llagap text,
  p_name_variants text[],
  p_gender text,
  p_life_status text,
  p_birth_year integer,
  p_birth_month integer,
  p_birth_day integer,
  p_birth_approximate boolean,
  p_birth_place text,
  p_death_year integer,
  p_death_month integer,
  p_death_day integer,
  p_death_approximate boolean,
  p_biography text,
  p_personal_history text,
  p_notes text
)
returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  new_person_id uuid;
  violated text;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree_shared(p_tree_id);

  -- Roli kontrollohet përsëri, sepse mund të ketë ndryshuar gjatë pritjes
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'create_person');

  insert into app.persons (
    tree_id, first_name, last_name, birth_last_name, father_name, llagap,
    gender, life_status,
    birth_year, birth_month, birth_day, birth_approximate, birth_place,
    death_year, death_month, death_day, death_approximate,
    biography, personal_history, notes,
    created_by, updated_by
  )
  values (
    p_tree_id,
    app.clean_text(p_first_name), app.clean_text(p_last_name),
    app.clean_text(p_birth_last_name), app.clean_text(p_father_name), app.clean_text(p_llagap),
    p_gender, p_life_status,
    p_birth_year, p_birth_month, p_birth_day, p_birth_approximate, app.clean_text(p_birth_place),
    p_death_year, p_death_month, p_death_day, p_death_approximate,
    app.clean_text(p_biography), app.clean_text(p_personal_history), app.clean_text(p_notes),
    app.current_user_id(), app.current_user_id()
  )
  returning id into new_person_id;

  perform app.require_past_date(p_birth_year, p_birth_month, p_birth_day);
  perform app.require_past_date(p_death_year, p_death_month, p_death_day);

  insert into app.person_name_variants (tree_id, person_id, name, created_by)
  select p_tree_id, new_person_id, n, app.current_user_id()
  from unnest(app.clean_name_variants(p_name_variants)) as n;

  return new_person_id;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when check_violation or not_null_violation then
    get stacked diagnostics violated = constraint_name;
    perform app.raise_person_error(violated);
end;
$$;

-- 3. Ndryshimi i gjithë rekordit, me optimistic locking. Kthen versionin e ri.
-- Kufizimi nuk është parametër: ndryshon vetëm me api.set_restricted().
create function api.update_person(
  p_tree_id uuid,
  p_person_id uuid,
  p_version integer,
  p_first_name text,
  p_last_name text,
  p_birth_last_name text,
  p_father_name text,
  p_llagap text,
  p_name_variants text[],
  p_gender text,
  p_life_status text,
  p_birth_year integer,
  p_birth_month integer,
  p_birth_day integer,
  p_birth_approximate boolean,
  p_birth_place text,
  p_death_year integer,
  p_death_month integer,
  p_death_day integer,
  p_death_approximate boolean,
  p_biography text,
  p_personal_history text,
  p_notes text
)
returns integer
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  old_person app.persons;
  new_person app.persons;
  new_variants text[];
  variants_changed boolean;
  new_version integer;
  violated text;
begin
  perform app.require_owner(p_tree_id);
  perform app.lock_tree_shared(p_tree_id);
  perform app.require_owner(p_tree_id);
  perform app.require_writable(p_tree_id, 'update_person');

  select * into old_person
  from app.persons as p
  where p.tree_id = p_tree_id and p.id = p_person_id
  for update;

  if not found then
    raise exception 'person_not_found';
  end if;

  if old_person.deleted_at is not null then
    raise exception 'person_in_trash';
  end if;

  if old_person.restricted_by_operator then
    raise exception 'person_restricted';
  end if;

  -- "is distinct from" refuzon edhe një version që mungon
  if p_version is distinct from old_person.version then
    raise exception 'version_conflict';
  end if;

  new_person := old_person;
  new_person.first_name := app.clean_text(p_first_name);
  new_person.last_name := app.clean_text(p_last_name);
  new_person.birth_last_name := app.clean_text(p_birth_last_name);
  new_person.father_name := app.clean_text(p_father_name);
  new_person.llagap := app.clean_text(p_llagap);
  new_person.gender := p_gender;
  new_person.life_status := p_life_status;
  new_person.birth_year := p_birth_year;
  new_person.birth_month := p_birth_month;
  new_person.birth_day := p_birth_day;
  new_person.birth_approximate := p_birth_approximate;
  new_person.birth_place := app.clean_text(p_birth_place);
  new_person.death_year := p_death_year;
  new_person.death_month := p_death_month;
  new_person.death_day := p_death_day;
  new_person.death_approximate := p_death_approximate;
  new_person.biography := app.clean_text(p_biography);
  new_person.personal_history := app.clean_text(p_personal_history);
  new_person.notes := app.clean_text(p_notes);

  new_variants := app.clean_name_variants(p_name_variants);
  variants_changed := new_variants is distinct from array(
    select v.name
    from app.person_name_variants as v
    where v.tree_id = p_tree_id and v.person_id = p_person_id
    order by v.name
  );

  -- Pa asnjë ndryshim: versioni dhe historiku mbeten siç janë
  if new_person is not distinct from old_person and not variants_changed then
    return old_person.version;
  end if;

  -- Edhe kur ndryshojnë vetëm variantet, versioni i personit rritet (A-10)
  update app.persons as p
  set
    first_name = new_person.first_name,
    last_name = new_person.last_name,
    birth_last_name = new_person.birth_last_name,
    father_name = new_person.father_name,
    llagap = new_person.llagap,
    gender = new_person.gender,
    life_status = new_person.life_status,
    birth_year = new_person.birth_year,
    birth_month = new_person.birth_month,
    birth_day = new_person.birth_day,
    birth_approximate = new_person.birth_approximate,
    birth_place = new_person.birth_place,
    death_year = new_person.death_year,
    death_month = new_person.death_month,
    death_day = new_person.death_day,
    death_approximate = new_person.death_approximate,
    biography = new_person.biography,
    personal_history = new_person.personal_history,
    notes = new_person.notes,
    updated_by = app.current_user_id()
  where p.id = p_person_id
  returning p.version into new_version;

  perform app.require_past_date(p_birth_year, p_birth_month, p_birth_day);
  perform app.require_past_date(p_death_year, p_death_month, p_death_day);

  delete from app.person_name_variants as v
  where v.tree_id = p_tree_id
    and v.person_id = p_person_id
    and v.name <> all (new_variants);

  insert into app.person_name_variants (tree_id, person_id, name, created_by)
  select p_tree_id, p_person_id, n, app.current_user_id()
  from unnest(new_variants) as n
  on conflict on constraint person_name_variants_person_name_key do nothing;

  return new_version;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
  when check_violation or not_null_violation then
    get stacked diagnostics violated = constraint_name;
    perform app.raise_person_error(violated);
end;
$$;

-- 4. Pronari dhe të drejtat, funksion pas funksioni
alter function app.clean_text(text) owner to app_owner;
alter function app.clean_name_variants(text[]) owner to app_owner;
alter function app.lock_tree_shared(uuid) owner to app_owner;
alter function app.require_past_date(integer, integer, integer) owner to app_owner;
alter function app.raise_person_error(text) owner to app_owner;
alter function api.create_person owner to app_owner;
alter function api.update_person owner to app_owner;

grant execute on function api.create_person to authenticated;
grant execute on function api.update_person to authenticated;
