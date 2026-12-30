-- Lista e personave (Hapi 4, "Leximet"). Prej saj niset trungu, dhe këtu gjendet
-- edhe një person pa lidhje, pa ia ditur emrin.

-- 50 persona për faqe, sipas alfabetit shqip: mbiemri, pastaj emri. Kush nuk ka mbiemër
-- del në fund. Faqja tjetër kërkohet me mbiemrin, emrin dhe ID-në e rreshtit të fundit,
-- prandaj lista vazhdon edhe kur ai person është fshirë ndërkohë.
--
-- Renditet vetëm sipas emrit, që duket gjithmonë. Kështu renditja nuk zbulon asgjë.
-- Bosh kur përdoruesi nuk është anëtar.
create function api.list_persons(
  p_tree_id uuid,
  p_after_last_name text default null,
  p_after_first_name text default null,
  p_after_id uuid default null
)
returns table (
  person_id uuid,
  first_name text,
  last_name text,
  birth_last_name text,
  father_name text,
  llagap text,
  gender text,
  birth_year integer,
  death_year integer,
  is_masked boolean
)
language sql
stable
set search_path = ''
as $$
  select
    v.id, v.first_name, v.last_name, v.birth_last_name, v.father_name, v.llagap,
    v.gender, v.birth_year, v.death_year, v.is_masked
  from app.visible_person(p_tree_id) as v
  where p_after_id is null
    or (
      v.last_name is null,
      coalesce(v.last_name, '') collate "sq-x-icu",
      coalesce(v.first_name, '') collate "sq-x-icu",
      v.id
    ) > (
      p_after_last_name is null,
      coalesce(p_after_last_name, ''),
      coalesce(p_after_first_name, ''),
      p_after_id
    )
  order by
    v.last_name is null,
    coalesce(v.last_name, '') collate "sq-x-icu",
    coalesce(v.first_name, '') collate "sq-x-icu",
    v.id
  limit 50;
$$;

alter function api.list_persons(uuid, text, text, uuid) owner to app_owner;
grant execute on function api.list_persons(uuid, text, text, uuid) to authenticated;
