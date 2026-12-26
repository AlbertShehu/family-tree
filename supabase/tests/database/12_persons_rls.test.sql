begin;

create extension if not exists pgtap with schema extensions;

select plan(16);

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
   'OWNER', 'LEFT', now());

insert into app.delete_operations (id, tree_id, actor_user_id) values
  ('00000000-0000-0000-0000-00000000d0aa', '00000000-0000-0000-0000-0000000000aa',
   '00000000-0000-0000-0000-000000000001');

-- Trungu A: Gjoni aktiv dhe Dilja në kosh. Trungu B: Vera. Trungu D: Luani.
insert into app.persons (id, tree_id, first_name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000aa', 'Gjon',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000aa', 'Dile',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000f3', '00000000-0000-0000-0000-0000000000bb', 'Vera',
   '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-0000000000f4', '00000000-0000-0000-0000-0000000000dd', 'Luan',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

update app.persons
set deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0aa'
where id = '00000000-0000-0000-0000-0000000000f2';

-- Çdo person ka një variant: emri i tij me "-v" në fund
insert into app.person_name_variants (tree_id, person_id, name, created_by)
select tree_id, id, first_name || '-v', created_by
from app.persons;

-- 1. Struktura
select is_empty(
  $$
    select t
    from unnest(
      array['app.persons', 'app.person_name_variants', 'app.delete_operations']
    ) as t
    where has_any_column_privilege('authenticated', t, 'SELECT')
  $$,
  'authenticated nuk lexon ende asnjë nga tri tabelat'
);

select is(
  (
    select count(*)::int
    from pg_policies
    where schemaname = 'app'
      and tablename in ('persons', 'person_name_variants', 'delete_operations')
      and cmd = 'SELECT'
      and roles = array['authenticated']::name[]
  ),
  3,
  'Çdo tabelë ka një politikë leximi, vetëm për authenticated'
);

select is_empty(
  $$
    select policyname
    from pg_policies
    where schemaname = 'app'
      and tablename in ('persons', 'person_name_variants', 'delete_operations')
      and cmd <> 'SELECT'
  $$,
  'Nuk ka asnjë politikë shkrimi'
);

-- Vetëm për këtë test: zhduket me rollback
grant select on app.persons, app.person_name_variants, app.delete_operations to authenticated;

-- Çfarë sheh përdoruesi i kyçur: personat | variantet | numri i operacioneve
create function pg_temp.shoh()
returns text
language sql
as $$
  select
    coalesce((select string_agg(first_name, ',' order by first_name collate "C")
              from app.persons), '')
    || ' | '
    || coalesce((select string_agg(name, ',' order by name collate "C")
                 from app.person_name_variants), '')
    || ' | '
    || (select count(*) from app.delete_operations);
$$;

grant execute on function pg_temp.shoh() to authenticated;

-- 2. Izolimi. Lexojmë si çdo përdorues dhe i kontrollojmë rezultatet në fund.
set local role authenticated;

select pg_temp.shoh() as pa_jwt \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select pg_temp.shoh() as agim \gset
select count(*) as agim_trungje from app.my_owned_tree_ids() \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
select pg_temp.shoh() as besa \gset
select count(*) as besa_trungje from app.my_owned_tree_ids() \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select pg_temp.shoh() as cena \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000004"}';
select pg_temp.shoh() as dritan \gset

reset role;

select is(:'pa_jwt'::text, ' |  | 0', 'Pa përdorues nuk duket asgjë');
select is(:'agim'::text, 'Dile,Gjon | Dile-v,Gjon-v | 1', 'Owner-i sheh edhe koshin e trungut të vet');
select is(:'besa'::text, 'Gjon | Gjon-v | 0', 'Viewer-i nuk sheh koshin dhe operacionet');
select is(:'cena'::text, 'Vera | Vera-v | 0', 'Owner-i i një trungu tjetër sheh vetëm trungun e vet');
select is(:'dritan'::text, ' |  | 0', 'Owner-i që është larguar nuk sheh asgjë');
select is(:'agim_trungje'::int, 1, 'Trungu DELETING nuk numërohet te trungjet e Owner-it');
select is(:'besa_trungje'::int, 0, 'Viewer-i nuk ka trungje si Owner');

-- 3. Ndryshimi i rolit vlen menjëherë, pa hyrje të re (SEC-21)
update app.memberships
set role = 'VIEWER'
where user_id = '00000000-0000-0000-0000-000000000001'
  and tree_id = '00000000-0000-0000-0000-0000000000aa';

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select pg_temp.shoh() as agim_viewer \gset
reset role;

select is(:'agim_viewer'::text, 'Gjon | Gjon-v | 0', 'Kush kalon në Viewer e humb koshin menjëherë');

-- 4. Shkrimi mbetet i mbyllur edhe për Owner-in
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';

select throws_ok(
  $$ update app.persons set first_name = 'Tjetër' $$,
  '42501', null, 'UPDATE direkt te personat refuzohet'
);
select throws_ok(
  $$ delete from app.persons $$,
  '42501', null, 'DELETE direkt te personat refuzohet'
);
select throws_ok(
  $$ delete from app.person_name_variants $$,
  '42501', null, 'DELETE direkt te variantet refuzohet'
);
select throws_ok(
  $$ update app.delete_operations set restored_at = now() $$,
  '42501', null, 'UPDATE direkt te operacionet refuzohet'
);

reset role;

-- 5. anon
select ok(
  not has_function_privilege('anon', 'app.my_owned_tree_ids()', 'EXECUTE'),
  'anon nuk e ekzekuton my_owned_tree_ids'
);

select * from finish();

rollback;
