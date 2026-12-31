begin;

create extension if not exists pgtap with schema extensions;

select plan(41);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi dhe Besa: Owner te trungu A
--   Cena: Viewer te trungu A
--   Dritani: Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000002', 'b@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test'),
  ('00000000-0000-0000-0000-000000000004', 'd@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000002', 'Besa', 'sq', now()),
  ('00000000-0000-0000-0000-000000000003', 'Cena', 'de', now()),
  ('00000000-0000-0000-0000-000000000004', 'Dritan', 'en', now());

insert into app.trees (id, name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000aa', 'Trungu A',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000bb', 'Trungu B',
   '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000004');

insert into app.memberships (tree_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000002', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000003', 'VIEWER'),
  ('00000000-0000-0000-0000-0000000000bb', '00000000-0000-0000-0000-000000000004', 'OWNER');

-- Kush e bën kërkesën. Pa argument: askush.
create function pg_temp.hyr(p_nr integer default null)
returns void
language sql
as $$
  select set_config(
    'request.jwt.claims',
    case when p_nr is null then ''
      else format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr) end,
    true
  );
$$;

-- Formulari: vlerat bazë të Gjonit, me ndryshimet që jep testi.
create function pg_temp.formulari(p_ndryshimet jsonb)
returns app.persons
language sql
as $$
  select jsonb_populate_record(
    null::app.persons,
    '{"first_name": "Gjon", "last_name": "Kola", "gender": "MALE", "life_status": "UNKNOWN",
      "birth_approximate": false, "death_approximate": false}' || p_ndryshimet
  );
$$;

-- Dy funksionet e mëposhtme kthejnë rezultatin e api ose kodin e gabimit.
create function pg_temp.krijo(
  p_ndryshimet jsonb default '{}', p_variantet text[] default '{}',
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
declare
  f app.persons := pg_temp.formulari(p_ndryshimet);
begin
  return api.create_person(
    p_tree_id, f.first_name, f.last_name, f.birth_last_name, f.father_name, f.llagap,
    p_variantet, f.gender, f.life_status,
    f.birth_year, f.birth_month, f.birth_day, f.birth_approximate, f.birth_place,
    f.death_year, f.death_month, f.death_day, f.death_approximate,
    f.biography, f.personal_history, f.notes
  );
exception
  when raise_exception then return sqlerrm;
end;
$$;

create function pg_temp.ndrysho(
  p_person_id uuid, p_version integer,
  p_ndryshimet jsonb default '{}', p_variantet text[] default '{}',
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
declare
  f app.persons := pg_temp.formulari(p_ndryshimet);
begin
  return api.update_person(
    p_tree_id, p_person_id, p_version,
    f.first_name, f.last_name, f.birth_last_name, f.father_name, f.llagap,
    p_variantet, f.gender, f.life_status,
    f.birth_year, f.birth_month, f.birth_day, f.birth_approximate, f.birth_place,
    f.death_year, f.death_month, f.death_day, f.death_approximate,
    f.biography, f.personal_history, f.notes
  );
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- 1. Kush krijon
select pg_temp.hyr();
select is(pg_temp.krijo(), 'not_authenticated', 'Pa hyrje nuk krijohet person');
select pg_temp.hyr(3);
select is(pg_temp.krijo(), 'not_owner', 'Viewer-i nuk krijon person');
select pg_temp.hyr(4);
select is(pg_temp.krijo(), 'tree_not_found', 'I huaji merr të njëjtin gabim si për një trung që mungon');

-- 2. Krijimi. Agimi e bën si një përdorues i vërtetë, me rolin authenticated.
select pg_temp.hyr(1);
set local role authenticated;
select api.create_person(
  '00000000-0000-0000-0000-0000000000aa',
  '  Gjon ', 'Kola', '', '   ', null,
  array[' Gjoni ', 'Gjoka', 'Gjoni', '', null],
  'MALE', 'UNKNOWN', 1950, 5, null, false, 'Shkodër',
  null, null, null, false, null, null, 'Shënim'
) as gjon \gset
reset role;

select results_eq(
  format(
    $$
      select first_name, birth_last_name, father_name, birth_year, birth_month, notes, version,
        created_by
      from app.persons where id = %L
    $$,
    :'gjon'
  ),
  $$
    values ('Gjon', null::text, null::text, 1950, 5, 'Shënim', 1,
      '00000000-0000-0000-0000-000000000001'::uuid)
  $$,
  'Personi ruhet, pa hapësira dhe me fushat bosh si mungesë vlere'
);

select is(
  (select array_agg(name order by name) from app.person_name_variants where person_id = :'gjon'),
  array['Gjoka', 'Gjoni'],
  'Variantet ruhen pa dyfishime dhe pa vlera bosh'
);

select results_eq(
  format(
    $$
      select table_name, count(*)::int
      from audit.log
      where actor_user_id = '00000000-0000-0000-0000-000000000001'
        and (row_id = %1$L or new ->> 'person_id' = %1$L)
      group by table_name order by table_name
    $$,
    :'gjon'
  ),
  $$ values ('person_name_variants', 2), ('persons', 1) $$,
  'Krijimi regjistrohet në audit me përdoruesin e saktë'
);

-- 3. Vlerat e gabuara marrin kodin e duhur
select is(pg_temp.krijo('{"first_name": " ", "last_name": ""}'), 'invalid_person_name', 'Pa emër dhe mbiemër');
select is(pg_temp.krijo(jsonb_build_object('llagap', repeat('a', 101))), 'invalid_person_name', 'Llagap shumë i gjatë');
select is(pg_temp.krijo('{}', array[repeat('a', 101)]), 'invalid_person_name', 'Variant shumë i gjatë');
select is(pg_temp.krijo('{"birth_year": 1900, "birth_month": 2, "birth_day": 30}'), 'invalid_person_date', '30 shkurt');
select is(pg_temp.krijo('{"death_year": 1950}'), 'invalid_person_date', 'Datë vdekjeje pa DECEASED');
select is(pg_temp.krijo('{"gender": "male"}'), 'invalid_person_data', 'Gjini jashtë fjalorit');
select is(pg_temp.krijo('{"gender": null}'), 'invalid_person_data', 'Gjini që mungon');
select is(pg_temp.krijo(jsonb_build_object('notes', repeat('a', 10001))), 'invalid_person_data', 'Shënime shumë të gjata');
select is(
  pg_temp.krijo('{}', array(select 'v' || n from generate_series(1, 21) as n)),
  'too_many_variants', '21 variante refuzohen'
);
select matches(
  pg_temp.krijo('{}', array(select 'v' || n from generate_series(1, 20) as n)),
  '^[0-9a-f-]{36}$', '20 variante lejohen'
);

-- 4. Datat në të ardhmen
-- Dy vjet, sepse më 31 dhjetor viti tjetër fillon nesër, dhe nesër lejohet
select is(
  pg_temp.krijo(jsonb_build_object('birth_year', extract(year from current_date)::int + 2)),
  'invalid_person_date', 'Një vit në të ardhmen refuzohet'
);
select matches(
  pg_temp.krijo(jsonb_build_object(
    'birth_year', extract(year from current_date + 1), 'birth_month', extract(month from current_date + 1),
    'birth_day', extract(day from current_date + 1)
  )),
  '^[0-9a-f-]{36}$', 'Nesër lejohet, për shkak të orës UTC'
);
select is(
  pg_temp.krijo(jsonb_build_object(
    'birth_year', extract(year from current_date + 2), 'birth_month', extract(month from current_date + 2),
    'birth_day', extract(day from current_date + 2)
  )),
  'invalid_person_date', 'Pasnesër refuzohet'
);

-- 5. Kush ndryshon
select pg_temp.hyr(3);
select is(pg_temp.ndrysho(:'gjon', 1), 'not_owner', 'Viewer-i nuk ndryshon person');
select pg_temp.hyr(4);
select is(pg_temp.ndrysho(:'gjon', 1), 'tree_not_found', 'I huaji nuk ndryshon person');
select is(
  pg_temp.ndrysho(:'gjon', 1, '{}', '{}', '00000000-0000-0000-0000-0000000000bb'),
  'person_not_found', 'Personi i një trungu tjetër nuk gjendet'
);

-- 6. Versioni. Gjoni ka tani versionin 1.
select pg_temp.hyr(1);
select is(
  pg_temp.ndrysho(:'gjon', 1, '{"father_name": "Pal"}', array['Gjoni', 'Gjin']),
  '2', 'Ruajtja e personit bashkë me variantet jep një version të vetëm'
);

select is(
  (select array_agg(name order by name) from app.person_name_variants where person_id = :'gjon'),
  array['Gjin', 'Gjoni'],
  'Varianti i ri shtohet dhe ai që mungon hiqet'
);

select is(
  (
    select count(*)::int
    from audit.log
    where table_name = 'person_name_variants'
      and coalesce(new, old) ->> 'person_id' = :'gjon'
      and coalesce(new, old) ->> 'name' = 'Gjoni'
  ),
  1, 'Varianti që nuk ndryshon nuk preket'
);

select is(
  (select row(birth_year, notes)::text from app.persons where id = :'gjon'),
  '(,)', 'Fusha që dërgohet bosh fshihet'
);

select is(
  pg_temp.ndrysho(:'gjon', 2, '{"father_name": " Pal "}', array['Gjin', 'Gjoni']),
  '2', 'Ruajtja pa asnjë ndryshim nuk e rrit versionin'
);

select is(
  (select count(*)::int from audit.log where table_name = 'persons' and row_id = :'gjon'),
  2, 'Ruajtja pa ndryshim nuk lë gjurmë në audit'
);

select is(
  pg_temp.ndrysho(:'gjon', 2, '{"father_name": "Pal"}', array['Gjin']),
  '3', 'Ndryshimi vetëm i varianteve e rrit versionin'
);

select pg_temp.hyr(2);
select is(
  pg_temp.ndrysho(:'gjon', 2, '{"llagap": "Kolaj"}'),
  'version_conflict', 'Versioni i vjetër refuzohet, edhe kur ndryshon një fushë tjetër'
);
select is(pg_temp.ndrysho(:'gjon', null), 'version_conflict', 'Pa version refuzohet');

select is(
  (select row(father_name, llagap, version)::text from app.persons where id = :'gjon'),
  '(Pal,,3)', 'Ruajtja e refuzuar nuk ndryshon asgjë'
);

select is(
  pg_temp.ndrysho(:'gjon', 3, '{"birth_year": 3000}'),
  'invalid_person_date', 'Data në të ardhmen refuzohet edhe te ndryshimi'
);

-- 7. Kufizimi. Agimi e ka hapur formularin me versionin 3, ndërkohë Besa e kufizon personin.
update app.persons set restricted_by_owner = true where id = :'gjon';

select pg_temp.hyr(1);
select is(
  pg_temp.ndrysho(:'gjon', 3, '{"father_name": "Ndue"}'),
  'version_conflict', 'Formulari i hapur para kufizimit merr konflikt'
);
select is(
  (select restricted_by_owner from app.persons where id = :'gjon'),
  true, 'Kufizimi mbetet pas ruajtjes së refuzuar'
);
select is(
  pg_temp.ndrysho(:'gjon', 4, '{"father_name": "Ndue"}'),
  '5', 'Me versionin e ri, Owner-i e ndryshon personin që ka kufizuar një Owner'
);
select is(
  (select restricted_by_owner from app.persons where id = :'gjon'),
  true, 'Kufizimi mbetet edhe pas ruajtjes së suksesshme'
);

update app.persons set restricted_by_operator = true where id = :'gjon';
select is(
  pg_temp.ndrysho(:'gjon', 6, '{"father_name": "Pal"}'),
  'person_restricted', 'Personi i kufizuar nga operatori nuk ndryshohet'
);

-- 8. Koshi dhe trungu në pritje të fshirjes
insert into app.delete_operations (id, tree_id, actor_user_id) values
  ('00000000-0000-0000-0000-00000000d0aa', '00000000-0000-0000-0000-0000000000aa',
   '00000000-0000-0000-0000-000000000001');
update app.persons
set restricted_by_operator = false, deleted_at = now(),
  delete_op_id = '00000000-0000-0000-0000-00000000d0aa'
where id = :'gjon';
select is(pg_temp.ndrysho(:'gjon', 7), 'person_in_trash', 'Personi në kosh nuk ndryshohet');

update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(), deletion_due_at = now() + interval '30 days'
where id = '00000000-0000-0000-0000-0000000000aa';
select is(pg_temp.krijo(), 'tree_read_only', 'Trungu në pritje nuk pranon persona të rinj');
select is(pg_temp.ndrysho(:'gjon', 7), 'tree_read_only', 'Trungu në pritje nuk pranon ndryshime');

select * from finish();

rollback;
