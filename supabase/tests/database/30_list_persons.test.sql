begin;

create extension if not exists pgtap with schema extensions;

select plan(13);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1): Owner te trungjet A dhe C
--   Besa (2): Viewer te trungjet A dhe C
--   Cena (3): Owner te trungu B, nuk lidhet me të tjerët
insert into auth.users (id, email)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, nr || '@example.test'
from generate_series(1, 3) as nr;

insert into app.profiles (user_id, display_name, language, age_confirmed_at)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, 'Emri', 'sq', now()
from generate_series(1, 3) as nr;

\set agim '00000000-0000-0000-0000-000000000001'
\set besa '00000000-0000-0000-0000-000000000002'
\set cena '00000000-0000-0000-0000-000000000003'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set c '00000000-0000-0000-0000-0000000000cc'
\set op '00000000-0000-0000-0000-00000000d0aa'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'cena', :'cena'),
  (:'c', 'Trungu C', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', :'besa', 'VIEWER'),
  (:'b', :'cena', 'OWNER'),
  (:'c', :'agim', 'OWNER'),
  (:'c', :'besa', 'VIEWER');

insert into app.delete_operations (id, tree_id, actor_user_id) values (:'op', :'a', :'agim');

-- 1. Trungu A: alfabeti, mbiemri që mungon, emri që mungon, koshi dhe një trung tjetër
insert into app.persons (
  tree_id, first_name, last_name, father_name, llagap, life_status, birth_year, death_year,
  deleted_at, delete_op_id, created_by, updated_by
)
select
  trungu::uuid, emri, mbiemri, babai, llagapi, statusi, lindja, vdekja,
  case when ne_kosh then now() end, case when ne_kosh then :'op'::uuid end, :'agim', :'agim'
from (values
  (:'a', 'Zana',  null,     null,  null,     'DECEASED', 1900, 1980, false),
  (:'a', 'Dritan', 'Dhima', null,  null,     'DECEASED', 1901, 1981, false),
  (:'a', 'Dritan', 'Duka',  null,  null,     'DECEASED', 1902, 1982, false),
  (:'a', 'Çlirim', 'Çela',  null,  null,     'DECEASED', 1903, 1983, false),
  (:'a', 'Cen',    'Cukali', null, null,     'DECEASED', 1904, 1984, false),
  (:'a', 'Kol',    'Duka',  'Pal', 'Kodra',  'ALIVE',    1950, null, false),
  (:'a', null,     'Duka',  null,  null,     'DECEASED', 1905, 1985, false),
  (:'a', 'Fshirë', 'Alia',  null,  null,     'DECEASED', 1906, 1986, true),
  (:'b', 'Huaj',   'Alia',  null,  null,     'DECEASED', 1907, 1987, false)
) as v (trungu, emri, mbiemri, babai, llagapi, statusi, lindja, vdekja, ne_kosh);

-- 2. Trungu C: 120 persona. Çdo i treti nuk ka mbiemër, dhe shumë kanë të njëjtin emër.
insert into app.persons (tree_id, first_name, last_name, created_by, updated_by)
select
  :'c', (array['Çlirim', 'Cen', 'Gjon'])[1 + nr % 3],
  case when nr % 3 > 0 then (array['Çela', 'Cukali'])[1 + nr % 2] end, :'agim', :'agim'
from generate_series(1, 120) as nr;

create function pg_temp.hyr(p_id text)
returns void
language sql
as $$ select set_config('request.jwt.claims', jsonb_build_object('sub', p_id)::text, true) $$;

-- Lexon të gjitha faqet, njërën pas tjetrës, si faqja e listës
create function pg_temp.lexo(p_tree uuid)
returns table (faqja integer, vendi bigint, r jsonb)
language plpgsql
as $$
declare
  personat jsonb;
begin
  for faqe in 1 .. 10 loop
    -- Çdo faqe vazhdon pas personit të fundit të faqes së mëparshme
    personat := (
      select jsonb_agg(to_jsonb(l))
      from api.list_persons(
        p_tree, personat -> -1 ->> 'last_name', personat -> -1 ->> 'first_name',
        (personat -> -1 ->> 'person_id')::uuid
      ) as l
    );
    exit when personat is null;
    return query
      select faqe, e.vendi, e.person
      from jsonb_array_elements(personat) with ordinality as e (person, vendi);
  end loop;
end;
$$;

create temp table lista (kush text, trungu text, faqja integer, vendi bigint, r jsonb);
grant select, insert on lista to authenticated;
grant execute on function pg_temp.hyr(text), pg_temp.lexo(uuid) to authenticated;

set local role authenticated;
select pg_temp.hyr(:'agim');
insert into lista select 'owner', 'a', * from pg_temp.lexo(:'a');
insert into lista select 'owner', 'c', * from pg_temp.lexo(:'c');
insert into lista select 'owner', 'b', * from pg_temp.lexo(:'b');
select pg_temp.hyr(:'besa');
insert into lista select 'viewer', 'a', * from pg_temp.lexo(:'a');
insert into lista select 'viewer', 'c', * from pg_temp.lexo(:'c');
select pg_temp.hyr(:'cena');
insert into lista select 'huaj', 'a', * from pg_temp.lexo(:'a');
reset role;

create function pg_temp.emrat(p_kush text)
returns text
language sql
as $$
  select string_agg(concat_ws(' ', r ->> 'first_name', r ->> 'last_name'), ', ' order by faqja, vendi)
  from lista where kush = p_kush and trungu = 'a'
$$;

select is(
  pg_temp.emrat('owner'),
  'Cen Cukali, Çlirim Çela, Duka, Dritan Duka, Kol Duka, Dritan Dhima, Zana',
  'Alfabeti shqip: Ç pas C, Dh pas D. Kush nuk ka mbiemër del në fund'
);
select is(pg_temp.emrat('viewer'), pg_temp.emrat('owner'), 'Viewer-i sheh të njëjtën renditje');
select is(
  (select count(*) from lista where kush = 'huaj'), 0::bigint, 'I huaji merr një listë bosh'
);
select is(
  (select count(*) from lista where kush = 'owner' and trungu = 'b'), 0::bigint,
  'Edhe një Owner nuk sheh asgjë te trungu i dikujt tjetër'
);

-- 3. Fushat, para dhe pas maskimit
select is(
  (
    select jsonb_strip_nulls(r) - 'person_id'
    from lista where kush = 'owner' and r ->> 'first_name' = 'Kol'
  ),
  '{
    "first_name": "Kol", "last_name": "Duka", "father_name": "Pal", "llagap": "Kodra",
    "gender": "UNKNOWN", "birth_year": 1950, "is_masked": false
  }'::jsonb,
  'Owner-i sheh babain dhe llagapin, për të dalluar dy emra të njëjtë'
);
select is(
  (
    select jsonb_strip_nulls(r) - 'person_id'
    from lista where kush = 'viewer' and r ->> 'first_name' = 'Kol'
  ),
  '{
    "first_name": "Kol", "last_name": "Duka", "gender": "UNKNOWN", "birth_year": 1950,
    "is_masked": true
  }'::jsonb,
  'Viewer-i merr vetëm fushat e dukshme të një të gjalli'
);

-- 4. Faqet
select is(
  (
    select array_agg(sa order by faqja)
    from (
      select faqja, count(*) as sa from lista where kush = 'owner' and trungu = 'c' group by faqja
    ) as f
  ),
  array[50, 50, 20]::bigint[], '120 persona vijnë në tri faqe'
);
select is(
  (select count(distinct r ->> 'person_id') from lista where kush = 'owner' and trungu = 'c'),
  120::bigint, 'Asnjë person nuk mungon dhe asnjë nuk përsëritet'
);
select is(
  (
    select array_agg(r ->> 'person_id' order by faqja, vendi)
    from lista where kush = 'owner' and trungu = 'c'
  ),
  (
    select array_agg(
      id::text
      order by last_name collate "sq-x-icu" nulls last, first_name collate "sq-x-icu", id
    )
    from app.persons where tree_id = :'c'
  ),
  'Faqet bashkë japin renditjen e plotë'
);
select is(
  (
    select array_agg(r ->> 'person_id' order by faqja, vendi)
    from lista where kush = 'viewer' and trungu = 'c'
  ),
  (
    select array_agg(r ->> 'person_id' order by faqja, vendi)
    from lista where kush = 'owner' and trungu = 'c'
  ),
  'Edhe për Viewer-in'
);

-- 5. Personi i fundit i faqes së parë fshihet para se të kërkohet e dyta
select r ->> 'person_id' as id, r ->> 'last_name' as mbiemri, r ->> 'first_name' as emri
from lista where kush = 'owner' and trungu = 'c' and faqja = 1 and vendi = 50 \gset fundit_
select r ->> 'person_id' as tjetri
from lista where kush = 'owner' and trungu = 'c' and faqja = 2 and vendi = 1 \gset
insert into app.delete_operations (id, tree_id, actor_user_id)
values ('00000000-0000-0000-0000-00000000d0cc', :'c', :'agim');
update app.persons
set deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0cc'
where id = :'fundit_id';

set local role authenticated;
select pg_temp.hyr(:'agim');
select count(*) as sa, (array_agg(l.person_id))[1] as pari
from api.list_persons(:'c', :'fundit_mbiemri', :'fundit_emri', :'fundit_id') as l \gset pas_
reset role;
select is(:'pas_pari'::text, :'tjetri'::text, 'Faqja e dytë vazhdon aty ku mbeti');
select is(:'pas_sa'::int, 50, 'Dhe mbetet e plotë');

-- 6. Një Viewer i hequr
update app.memberships set status = 'REVOKED', ended_at = now()
where tree_id = :'a' and user_id = :'besa';
set local role authenticated;
select pg_temp.hyr(:'besa');
select count(*) as sa from api.list_persons(:'a') \gset hequr_
reset role;
select is(:'hequr_sa'::int, 0, 'Një Viewer i hequr nuk merr më asgjë');

select * from finish();

rollback;
