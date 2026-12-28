begin;

create extension if not exists pgtap with schema extensions;

select plan(15);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi: Owner te trungu A dhe te trungu D, që është duke u fshirë
--   Besa: Viewer te trungu A
--   Cena: Owner te trungu B, nuk lidhet me trungun A
--   Dritani: është larguar nga trungu A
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
   '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-0000000000dd', 'Trungu D',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

update app.trees
set status = 'DELETING', deletion_requested_at = now(), deletion_due_at = now()
where id = '00000000-0000-0000-0000-0000000000dd';

insert into app.memberships (tree_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000002', 'VIEWER'),
  ('00000000-0000-0000-0000-0000000000bb', '00000000-0000-0000-0000-000000000003', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000dd', '00000000-0000-0000-0000-000000000001', 'OWNER');

insert into app.memberships (tree_id, user_id, role, status, ended_at) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000004',
   'VIEWER', 'LEFT', now());

-- 1. Matrica: 3 statuse x 5 mosha x 4 kufizime = 60 persona.
-- Çfarë pritet pa kufizim shkruhet me dorë, rresht për rresht.
create temp table pritja (life_status text, mosha text, access text);

insert into pritja values
  ('ALIVE',    'i rritur',       'PARTIAL'),
  ('ALIVE',    'i mitur',        'MINIMAL'),
  ('ALIVE',    'pa vit',         'MINIMAL'),
  ('ALIVE',    'rreth, i vjetër', 'PARTIAL'),
  ('ALIVE',    'rreth, i ri',    'MINIMAL'),
  ('UNKNOWN',  'i rritur',       'PARTIAL'),
  ('UNKNOWN',  'i mitur',        'MINIMAL'),
  ('UNKNOWN',  'pa vit',         'MINIMAL'),
  ('UNKNOWN',  'rreth, i vjetër', 'PARTIAL'),
  ('UNKNOWN',  'rreth, i ri',    'MINIMAL'),
  ('DECEASED', 'i rritur',       'FULL'),
  ('DECEASED', 'i mitur',        'FULL'),
  ('DECEASED', 'pa vit',         'FULL'),
  ('DECEASED', 'rreth, i vjetër', 'FULL'),
  ('DECEASED', 'rreth, i ri',    'FULL');

-- Vitet llogariten nga dita e sotme, që testi të vlejë edhe pas disa vitesh
create temp table moshat (mosha text, vjet integer, muaji integer, dita integer, rreth boolean);

insert into moshat values
  ('i rritur',        40,   5,    10,   false),
  ('i mitur',         10,   5,    10,   false),
  ('pa vit',          null, null, null, false),
  ('rreth, i vjetër', 80,   null, null, true),
  ('rreth, i ri',     25,   null, null, true);

create temp table rastet as
select
  gen_random_uuid() as id,
  p.life_status,
  p.mosha,
  nga_owner,
  nga_operatori,
  case when nga_owner or nga_operatori then 'MINIMAL' else p.access end as access
from pritja as p
cross join (values (false), (true)) as a (nga_owner)
cross join (values (false), (true)) as b (nga_operatori);

-- Çdo fushë është e plotësuar, që asnjë rrjedhje të mos kalojë pa u parë
insert into app.persons (
  id, tree_id, first_name, last_name, birth_last_name, father_name, llagap,
  gender, life_status,
  birth_year, birth_month, birth_day, birth_approximate, birth_place,
  death_year, death_month, death_day,
  biography, personal_history, notes,
  restricted_by_owner, restricted_by_operator, created_by, updated_by
)
select
  r.id, '00000000-0000-0000-0000-0000000000aa', 'Emri', 'Mbiemri', 'Lindja', 'Babai', 'Llagapi',
  'FEMALE', r.life_status,
  extract(year from current_date)::int - m.vjet, m.muaji, m.dita, m.rreth, 'Vendi',
  case when r.life_status = 'DECEASED' then extract(year from current_date)::int end,
  case when r.life_status = 'DECEASED' then 1 end,
  case when r.life_status = 'DECEASED' then 1 end,
  'Biografia', 'Historia', 'Shënimet',
  r.nga_owner, r.nga_operatori,
  '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'
from rastet as r
join moshat as m using (mosha);

insert into app.person_name_variants (tree_id, person_id, name, created_by)
select '00000000-0000-0000-0000-0000000000aa', id, 'Varianti',
  '00000000-0000-0000-0000-000000000001'
from rastet;

-- Rreshti i plotë i çdo personi, siç është në tabelë
create temp table origjinali as
select
  p.id,
  to_jsonb(p)
    - array['created_by', 'updated_by', 'created_at', 'updated_at', 'deleted_at', 'delete_op_id']
    || '{"name_variants": ["Varianti"]}' as rreshti
from app.persons as p;

-- Çfarë kthen funksioni për secilin përdorues
create temp table rezultati (kush text, id uuid, rreshti jsonb);
grant insert on rezultati to authenticated;

set local role authenticated;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
insert into rezultati
select 'owner', v.id, to_jsonb(v)
from app.visible_person('00000000-0000-0000-0000-0000000000aa') as v;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
insert into rezultati
select 'viewer', v.id, to_jsonb(v)
from app.visible_person('00000000-0000-0000-0000-0000000000aa') as v;

reset role;

select results_eq(
  $$ select kush, count(*)::int from rezultati group by kush order by kush $$,
  $$ values ('owner', 60), ('viewer', 60) $$,
  'Matrica ka 120 kombinime'
);

select is_empty(
  $$
    select r.life_status, r.mosha, r.nga_owner, r.nga_operatori
    from rastet as r
    join origjinali as o using (id)
    left join rezultati as v on v.id = r.id and v.kush = 'owner'
    where v.rreshti is distinct from
      o.rreshti || jsonb_build_object(
        'viewer_access', r.access, 'is_masked', false, 'are_parents_hidden', false
      )
  $$,
  'Owner-i sheh çdo fushë, dhe si e sheh Viewer-i secilin person'
);

-- Për Viewer-in krahasohen vetëm fushat me vlerë: çdo fushë tepër është rrjedhje
create function pg_temp.gabimet(p_access text, p_fushat text[])
returns table (life_status text, mosha text, nga_owner boolean, nga_operatori boolean)
language sql
as $$
  select r.life_status, r.mosha, r.nga_owner, r.nga_operatori
  from rastet as r
  join origjinali as o using (id)
  left join rezultati as v on v.id = r.id and v.kush = 'viewer'
  where r.access = p_access
    and jsonb_strip_nulls(v.rreshti) is distinct from
      jsonb_build_object(
        'is_masked', p_access <> 'FULL',
        'are_parents_hidden', r.nga_owner or r.nga_operatori
      )
      || (
        select jsonb_object_agg(f.key, f.value)
        from jsonb_each(jsonb_strip_nulls(o.rreshti)) as f
        where f.key = any (p_fushat)
      );
$$;

select is_empty(
  $$ select * from pg_temp.gabimet('MINIMAL', array['id', 'tree_id', 'first_name', 'last_name']) $$,
  'Rasti minimal: vetëm emri dhe mbiemri'
);

select is_empty(
  $$
    select * from pg_temp.gabimet('PARTIAL', array[
      'id', 'tree_id', 'first_name', 'last_name', 'gender', 'birth_year', 'birth_approximate'
    ])
  $$,
  'Rasti i pjesshëm: edhe gjinia, viti i lindjes dhe shenja rreth'
);

select is_empty(
  $$
    select * from pg_temp.gabimet('FULL', array[
      'id', 'tree_id', 'first_name', 'last_name', 'birth_last_name', 'father_name', 'llagap',
      'name_variants', 'gender', 'life_status',
      'birth_year', 'birth_month', 'birth_day', 'birth_approximate', 'birth_place',
      'death_year', 'death_month', 'death_day', 'death_approximate',
      'biography', 'personal_history'
    ])
  $$,
  'Rasti i plotë: gjithë profili, pa shënimet, kufizimin dhe versionin'
);

select results_eq(
  $$ select access, count(*)::int from rastet group by access order by access $$,
  $$ values ('FULL', 5), ('MINIMAL', 51), ('PARTIAL', 4) $$,
  'Të tria rastet janë vërtet në matricë'
);

select is(
  (select count(*)::int from rezultati where kush = 'viewer' and rreshti::text like '%Shënimet%'),
  0,
  'Shënimet nuk i arrijnë kurrë Viewer-it'
);

-- 2. Izolimi, koshi dhe një person i vetëm
insert into app.delete_operations (id, tree_id, actor_user_id) values
  ('00000000-0000-0000-0000-00000000d0aa', '00000000-0000-0000-0000-0000000000aa',
   '00000000-0000-0000-0000-000000000001');

insert into app.persons (id, tree_id, first_name, life_status, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000aa', 'Gjon',
   'DECEASED', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000aa', 'Dile',
   'DECEASED', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000f3', '00000000-0000-0000-0000-0000000000dd', 'Luan',
   'DECEASED', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

update app.persons
set deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0aa'
where id = '00000000-0000-0000-0000-0000000000f2';

update app.persons set notes = 'Vetëm për pronarët'
where id = '00000000-0000-0000-0000-0000000000f1';

-- Emri dhe shënimet e personave që kthehen, ose 'asgjë'
create function pg_temp.emri(p_tree_id uuid, p_person_id uuid)
returns text
language sql
as $$
  select coalesce(string_agg(v.first_name || ':' || coalesce(v.notes, '-'), ','), 'asgjë')
  from app.visible_person(p_tree_id, array[p_person_id]) as v;
$$;

grant execute on function pg_temp.emri(uuid, uuid) to authenticated;

\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set d '00000000-0000-0000-0000-0000000000dd'
\set gjon '00000000-0000-0000-0000-0000000000f1'
\set dile '00000000-0000-0000-0000-0000000000f2'
\set luan '00000000-0000-0000-0000-0000000000f3'

set local role authenticated;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select pg_temp.emri(:'a', :'gjon') as owner_gjon \gset
select pg_temp.emri(:'a', :'dile') as owner_kosh \gset
select pg_temp.emri(:'b', :'gjon') as trung_i_gabuar \gset
select pg_temp.emri(:'d', :'luan') as duke_u_fshire \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
select pg_temp.emri(:'a', :'gjon') as viewer_gjon \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select pg_temp.emri(:'a', null) as i_huaj \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000004"}';
select pg_temp.emri(:'a', null) as i_larguar \gset

reset role;

select is(:'owner_gjon'::text, 'Gjon:Vetëm për pronarët', 'Një person i vetëm, me shënimet për Owner-in');
select is(:'viewer_gjon'::text, 'Gjon:-', 'I njëjti person pa shënimet për Viewer-in');
select is(:'owner_kosh'::text, 'asgjë', 'Personi në kosh nuk kthehet, as për Owner-in');
select is(:'trung_i_gabuar'::text, 'asgjë', 'Personi me trungun e gabuar nuk kthehet');
select is(:'duke_u_fshire'::text, 'asgjë', 'Trungu DELETING nuk kthen asgjë');
select is(:'i_huaj'::text, 'asgjë', 'Owner-i i një trungu tjetër nuk sheh asgjë');
select is(:'i_larguar'::text, 'asgjë', 'Anëtari i larguar nuk sheh asgjë');

-- 3. Ndryshimi i rolit vlen menjëherë
update app.memberships
set role = 'VIEWER'
where user_id = '00000000-0000-0000-0000-000000000001'
  and tree_id = :'a';

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select pg_temp.emri(:'a', :'gjon') as ish_owner \gset
reset role;

select is(:'ish_owner'::text, 'Gjon:-', 'Kush kalon në Viewer e merr maskimin menjëherë');

select * from finish();

rollback;
