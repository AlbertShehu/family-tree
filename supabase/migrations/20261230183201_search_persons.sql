-- Kërkimi i personave (K-12, SEC-34, Hapi 4, "Leximet").

-- unaccent heq shenjat diakritike: Kolë bëhet Kole, Müller bëhet Muller.
-- fuzzystrmatch numëron sa shkronja ndryshojnë mes dy fjalëve.
create extension if not exists unaccent with schema extensions;
create extension if not exists fuzzystrmatch with schema extensions;

-- Çdo fjalë e shkruar duhet të gjejë një fjalë në emrat e personit: të njëjtë, me të
-- njëjtin fillim ose me gabim. Lejohet 1 gabim nga 4 shkronja dhe 2 nga 8.
--
-- Krahasohen vetëm vlerat që kthen app.visible_person(), pra pas maskimit. As
-- rezultatet, as numri, as renditja nuk varen nga një fushë e fshehur.
--
-- Kthen më së shumti 50 persona, pa numrin total. Bosh kur ka më pak se 2 shkronja ose
-- kur përdoruesi nuk është anëtar.
create function api.search_persons(p_tree_id uuid, p_query text)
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
  with typed as materialized (
    select
      q.word,
      length(q.word) as letters,
      case when length(q.word) >= 8 then 2 when length(q.word) >= 4 then 1 else 0 end as errors
    from (
      select distinct u.word
      from unnest(string_to_array(
        translate(lower(extensions.unaccent(left(p_query, 100))), '-''’.,()/', '        '), ' '
      )) as u (word)
      where u.word <> ''
      order by u.word
      limit 10
    ) as q
  ),
  person as materialized (
    select
      v.id, v.first_name, v.last_name, v.birth_last_name, v.father_name, v.llagap,
      v.gender, v.birth_year, v.death_year, v.is_masked,
      string_to_array(translate(lower(extensions.unaccent(
        concat_ws(' ', v.first_name, v.last_name)
      )), '-''’.,()/', '        '), ' ') as main_words,
      string_to_array(translate(lower(extensions.unaccent(
        concat_ws(
          ' ', v.birth_last_name, v.father_name, v.llagap, array_to_string(v.name_variants, ' ')
        )
      )), '-''’.,()/', '        '), ' ') as other_words
    from app.visible_person(p_tree_id) as v
    where (select sum(t.letters) from typed as t) >= 2
  )
  select
    p.id, p.first_name, p.last_name, p.birth_last_name, p.father_name, p.llagap,
    p.gender, p.birth_year, p.death_year, p.is_masked
  from person as p
  cross join lateral (
    -- Më mirë: e njëjta fjalë, pastaj i njëjti fillim, pastaj me gabim. Në secilën,
    -- emri dhe mbiemri vijnë para fushave të tjera.
    select sum(best.score) as score, count(best.score) = count(*) as is_match
    from typed as t
    cross join lateral (
      select min(
        n.place + case
          when n.word = t.word then 0
          when starts_with(n.word, t.word) then 2
          when t.errors > 0
            and abs(length(n.word) - t.letters) <= t.errors
            and extensions.levenshtein_less_equal(n.word, t.word, t.errors) <= t.errors then 4
        end
      ) as score
      from (
        select unnest(p.main_words) as word, 0 as place
        union all
        select unnest(p.other_words), 1
      ) as n
    ) as best
  ) as m
  where m.is_match
  -- Alfabeti shqip: Ç pas C, Ë pas E, Dh pas D
  order by
    m.score,
    p.last_name collate "sq-x-icu",
    p.first_name collate "sq-x-icu",
    p.birth_year,
    p.id
  limit 50;
$$;

alter function api.search_persons(uuid, text) owner to app_owner;
grant execute on function api.search_persons(uuid, text) to authenticated;
