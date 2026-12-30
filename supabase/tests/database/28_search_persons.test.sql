begin;

create extension if not exists pgtap with schema extensions;

select plan(27);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1): Owner te trungu A
--   Besa (2): Viewer te trungu A
--   Cena (3): Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, nr || '@example.test'
from generate_series(1, 3) as nr;

insert into app.profiles (user_id, display_name, language, age_confirmed_at)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, 'Emri', 'sq', now()
from generate_series(1, 3) as nr;

\set agim '00000000-0000-0000-0000-000000000001'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set op '00000000-0000-0000-0000-00000000d0aa'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000002', 'VIEWER'),
  (:'b', '00000000-0000-0000-0000-000000000003', 'OWNER');

insert into app.delete_operations (id, tree_id, actor_user_id) values (:'op', :'a', :'agim');

-- Emri është çelësi i personit në këtë test
create function pg_temp.p(p_emri text)
returns uuid
language sql
immutable
as $$ select md5(p_emri)::uuid $$;

-- Koli është gjallë. Fushat e tij të fshehura kanë vlera që nuk i ka askush tjetër.
insert into app.persons (
  id, tree_id, first_name, last_name, birth_last_name, father_name, llagap,
  life_status, birth_year, created_by, updated_by
)
select pg_temp.p(emri), :'a', emri, mbiemri, vajzerise, babai, llagapi, statusi, viti, :'agim', :'agim'
from (values
  ('Gjon',     'Shehu',      null,      'Pal',     null,      'DECEASED', 1900),
  ('Gjoni',    'Marku',      null,      'Zef',     null,      'DECEASED', 1910),
  ('Pal',      'Gjonaj',     null,      'Gjon',    null,      'DECEASED', 1920),
  ('Kolë',     'Çelaj',      null,      null,      'Kodra',   'DECEASED', 1930),
  ('Hans',     'Müller',     null,      null,      null,      'DECEASED', 1935),
  ('Dilë',     'Bajraktari', 'Nikolli', null,      null,      'DECEASED', 1940),
  ('Ana-Maria', 'Deda',      null,      null,      null,      'DECEASED', 1945),
  ('Kol',      'Përvizi',    null,      'Vuksan',  'Shkëmbi', 'ALIVE',    1950)
) as v (emri, mbiemri, vajzerise, babai, llagapi, statusi, viti);

insert into app.person_name_variants (tree_id, person_id, name, created_by) values
  (:'a', pg_temp.p('Hans'), 'Hansgjergj', :'agim'),
  (:'a', pg_temp.p('Kol'), 'Nikollaq', :'agim');

-- Emrat që gjen kërkimi, në renditjen që kthen funksioni
create function pg_temp.kerko(p_nr integer, p_query text)
returns text
language plpgsql
as $$
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  return coalesce(
    (
      select string_agg(s.first_name, ' ')
      from api.search_persons('00000000-0000-0000-0000-0000000000aa', p_query) as s
    ),
    'asnjë'
  );
end;
$$;

create temp table kerkimet (nr integer, teksti text, gjetur text);
grant select, insert on kerkimet to authenticated;
grant execute on function pg_temp.p(text), pg_temp.kerko(integer, text) to authenticated;

set local role authenticated;
insert into kerkimet
select k.nr, t.teksti, pg_temp.kerko(k.nr, t.teksti)
from (values (1), (2), (3)) as k (nr)
cross join unnest(array[
  'gjon', 'Kola', 'Muller', 'MÜLER', 'celaj', 'Bajraktri', 'Bajrktri', 'Shku', 'marku gjoni',
  'gjon askushi', 'nikolli', 'kodra', 'hansgjergj', 'maria', 'ana-maria', 'vuksan', 'shkembi',
  'nikollaq', 'pervizi', 'G', '', '  ', 'k p', '%', repeat('a ', 200)
]) as t (teksti);
insert into kerkimet values (1, 'null', pg_temp.kerko(1, null));
reset role;

create function pg_temp.gjetur(p_nr integer, p_teksti text)
returns text
language sql
as $$ select gjetur from kerkimet where nr = p_nr and teksti = p_teksti $$;

-- 1. Shembujt e K-12
select is(
  pg_temp.gjetur(1, 'gjon'), 'Gjon Pal Gjoni',
  'I njëjti emër, pastaj emri i babait, pastaj i njëjti fillim'
);
select is(pg_temp.gjetur(1, 'Kola'), 'Kolë Kol', 'Kola gjen Kolë. Çelaj vjen para Përvizi, sipas alfabetit shqip');
select is(pg_temp.gjetur(1, 'Muller'), 'Hans', 'Muller gjen Müller');
select is(pg_temp.gjetur(1, 'MÜLER'), 'Hans', 'Edhe me gabim dhe me shkronja të mëdha');
select is(pg_temp.gjetur(1, 'celaj'), 'Kolë', 'Ç dhe c janë njësoj');

-- 2. Sa gabime lejohen
select is(pg_temp.gjetur(1, 'Bajraktri'), 'Dilë', 'Një gabim te një fjalë e gjatë');
select is(pg_temp.gjetur(1, 'Bajrktri'), 'Dilë', 'Dy gabime nga 8 shkronja');
select is(pg_temp.gjetur(1, 'Shku'), 'asnjë', 'Dy gabime te një fjalë e shkurtër janë shumë');

-- 3. Disa fjalë
select is(pg_temp.gjetur(1, 'marku gjoni'), 'Gjoni', 'Renditja e fjalëve nuk ka rëndësi');
select is(pg_temp.gjetur(1, 'gjon askushi'), 'asnjë', 'Çdo fjalë duhet të gjendet');

-- 4. Të gjitha fushat e emrit
select is(pg_temp.gjetur(2, 'nikolli'), 'Dilë', 'Mbiemri i lindjes');
select is(pg_temp.gjetur(2, 'kodra'), 'Kolë', 'Llagapi');
select is(pg_temp.gjetur(2, 'hansgjergj'), 'Hans', 'Varianti i emrit');
select is(pg_temp.gjetur(2, 'maria'), 'Ana-Maria', 'Pjesa e dytë e një emri me vizë');
select is(pg_temp.gjetur(2, 'ana-maria'), 'Ana-Maria', 'Emri i plotë me vizë');

-- 5. Koli i gjallë: Viewer-i nuk e gjen përmes një fushe të fshehur (SEC-34)
select is(
  (
    select array_agg(gjetur order by teksti)
    from kerkimet where nr = 1 and teksti in ('vuksan', 'shkembi', 'nikollaq')
  ),
  array['Kol Dilë', 'Kol', 'Kol'], 'Owner-i e gjen me babain, llagapin dhe variantin'
);
select is(
  (
    select array_agg(gjetur order by teksti)
    from kerkimet where nr = 2 and teksti in ('vuksan', 'shkembi', 'nikollaq')
  ),
  array['Dilë', 'asnjë', 'asnjë'], 'Viewer-i nuk e gjen me asnjërën'
);
select is(pg_temp.gjetur(2, 'pervizi'), 'Kol', 'Por e gjen me mbiemrin, që është i dukshëm');

-- 6. Kërkime pa kuptim
select is(
  (
    select array_agg(distinct gjetur)
    from kerkimet where nr = 1 and teksti in ('G', '', '  ', '%', 'null', repeat('a ', 200))
  ),
  array['asnjë'], 'Më pak se dy shkronja ose shenja nuk kthejnë askënd'
);
select is(pg_temp.gjetur(1, 'k p'), 'Kol', 'Dy fjalë me nga një shkronjë mjaftojnë');
select is(
  (select array_agg(distinct gjetur) from kerkimet where nr = 3), array['asnjë'],
  'I huaji nuk gjen askënd'
);

-- 7. Rreshti që kthehet
create temp table rreshtat (nr integer, r jsonb);
grant insert on rreshtat to authenticated;
set local role authenticated;
select pg_temp.kerko(1, '');
insert into rreshtat select 1, to_jsonb(s) from api.search_persons(:'a', 'pervizi') as s;
select pg_temp.kerko(2, '');
insert into rreshtat select 2, to_jsonb(s) from api.search_persons(:'a', 'pervizi') as s;
reset role;
select is(
  (select jsonb_strip_nulls(r) - 'person_id' from rreshtat where nr = 1),
  '{
    "first_name": "Kol", "last_name": "Përvizi", "father_name": "Vuksan", "llagap": "Shkëmbi",
    "gender": "UNKNOWN", "birth_year": 1950, "is_masked": false
  }'::jsonb,
  'Owner-i sheh edhe babain dhe llagapin, për të dalluar dy emra të njëjtë'
);
select is(
  (select jsonb_strip_nulls(r) - 'person_id' from rreshtat where nr = 2),
  '{
    "first_name": "Kol", "last_name": "Përvizi", "gender": "UNKNOWN", "birth_year": 1950,
    "is_masked": true
  }'::jsonb,
  'Viewer-i merr vetëm fushat e dukshme'
);

-- 8. Një fushë e fshehur nuk e ndryshon as renditjen
insert into app.persons (
  id, tree_id, first_name, last_name, father_name, life_status, created_by, updated_by
) values
  (pg_temp.p('i pari'), :'a', 'Tomas', 'Aliaj', null, 'ALIVE', :'agim', :'agim'),
  (pg_temp.p('i dyti'), :'a', 'Tomasi', 'Zogaj', 'Toma', 'ALIVE', :'agim', :'agim');
set local role authenticated;
select pg_temp.kerko(1, 'toma') as owner_toma, pg_temp.kerko(2, 'toma') as viewer_toma \gset
reset role;
select is(:'owner_toma'::text, 'Tomasi Tomas', 'Për Owner-in babai Toma e sjell të parin');
select is(:'viewer_toma'::text, 'Tomas Tomasi', 'Për Viewer-in renditen vetëm sipas emrit');

-- 9. Koshi dhe kufiri
update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p('Hans');
insert into app.persons (tree_id, first_name, created_by, updated_by)
select :'a', 'Shumica', :'agim', :'agim' from generate_series(1, 60);
set local role authenticated;
select pg_temp.kerko(1, 'muller') as ne_kosh \gset
select count(*) as shumica from api.search_persons(:'a', 'shumica') \gset
reset role;
select is(:'ne_kosh'::text, 'asnjë', 'Një person në kosh nuk gjendet');
select is(:'shumica'::int, 50, 'Më së shumti 50 rezultate');

select * from finish();

rollback;
