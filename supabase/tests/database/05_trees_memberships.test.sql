begin;

create extension if not exists pgtap with schema extensions;

select plan(17);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi: Owner te "Përbashkët", "Agimi" dhe te një trung DELETING
--   Besa: Viewer te "Përbashkët"
--   Cena: Owner te "Cena", nuk lidhet me askënd
--   Dritani: është larguar nga "Përbashkët"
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
  ('00000000-0000-0000-0000-0000000000aa', 'Përbashkët',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000bb', 'Agimi',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000cc', 'Cena',
   '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-0000000000dd', 'Duke u fshirë',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

update app.trees
set status = 'DELETING', deletion_requested_at = now(), deletion_due_at = now()
where id = '00000000-0000-0000-0000-0000000000dd';

insert into app.memberships (tree_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000002', 'VIEWER'),
  ('00000000-0000-0000-0000-0000000000bb', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000cc', '00000000-0000-0000-0000-000000000003', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000dd', '00000000-0000-0000-0000-000000000001', 'OWNER');

insert into app.memberships (tree_id, user_id, role, status, ended_at) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000004',
   'VIEWER', 'LEFT', now());

-- 1. Izolimi. Lexojmë si çdo përdorues dhe i kontrollojmë rezultatet në fund.
set local role authenticated;

select coalesce(string_agg(name, ',' order by name collate "C"), '') as trungjet_pa_jwt
from app.trees \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select coalesce(string_agg(name, ',' order by name collate "C"), '') as trungjet_agim
from app.trees \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
select coalesce(string_agg(name, ',' order by name collate "C"), '') as trungjet_besa
from app.trees \gset
select coalesce(string_agg(p.display_name || ':' || m.role, ',' order by p.display_name), '')
  as anetaret_besa
from app.memberships as m
join app.profiles as p on p.user_id = m.user_id \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select coalesce(string_agg(display_name, ',' order by display_name), '') as profilet_cena
from app.profiles \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000004"}';
select coalesce(string_agg(name, ',' order by name collate "C"), '') as trungjet_dritan
from app.trees \gset

reset role;

select is(:'trungjet_pa_jwt'::text, '', 'Pa përdorues nuk shihet asnjë trung');
select is(:'trungjet_agim'::text, 'Agimi,Përbashkët', 'Owner-i sheh trungjet e veta, jo atë DELETING');
select is(:'trungjet_besa'::text, 'Përbashkët', 'Viewer-i sheh vetëm trungun ku është anëtar');
select is(:'trungjet_dritan'::text, '', 'Ai që është larguar nuk sheh asgjë');
select is(:'anetaret_besa'::text, 'Agim:OWNER,Besa:VIEWER', 'Viewer-i sheh vetëm anëtarët aktivë');
select is(:'profilet_cena'::text, 'Cena', 'Profilet e trungjeve të tjera nuk shihen');

-- 2. Kontrolli i rolit, si Besa
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';

select is(
  app.require_member('00000000-0000-0000-0000-0000000000aa'),
  'VIEWER',
  'require_member kthen rolin e përdoruesit'
);

select throws_ok(
  $$ select app.require_owner('00000000-0000-0000-0000-0000000000aa') $$,
  'P0001', 'not_owner',
  'Viewer-i nuk kalon kontrollin e Owner-it'
);

select throws_ok(
  $$ select app.require_member('00000000-0000-0000-0000-0000000000cc') $$,
  'P0001', 'tree_not_found',
  'Një trung i huaj refuzohet'
);

select throws_ok(
  $$ select app.require_member('00000000-0000-0000-0000-0000000000ff') $$,
  'P0001', 'tree_not_found',
  'Një trung që nuk ekziston jep të njëjtin gabim'
);

-- 3. Qasja humbet menjëherë pas revokimit, me të njëjtën JWT
update app.memberships
set status = 'REVOKED', ended_at = now()
where user_id = '00000000-0000-0000-0000-000000000002';

set local role authenticated;
select coalesce(string_agg(name, ','), '') as trungjet_pas_revokimit
from app.trees \gset
reset role;

select is(:'trungjet_pas_revokimit'::text, '', 'Pas revokimit qasja humbet menjëherë');

select is(
  (
    select count(*)::int
    from audit.log
    where table_name = 'memberships'
      and operation = 'UPDATE'
      and old ->> 'status' = 'ACTIVE'
      and new ->> 'status' = 'REVOKED'
      and actor_user_id = '00000000-0000-0000-0000-000000000002'
  ),
  1,
  'Revokimi regjistrohet në audit log'
);

set local request.jwt.claims = '';

select throws_ok(
  $$ select app.require_member('00000000-0000-0000-0000-0000000000aa') $$,
  'P0001', 'not_authenticated',
  'Pa përdorues, kontrolli i rolit refuzohet'
);

-- 4. Rregullat e tabelave
select throws_ok(
  $$
    insert into app.memberships (tree_id, user_id, role) values
      ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'VIEWER')
  $$,
  '23505', null,
  'Një përdorues nuk është dy herë në të njëjtin trung'
);

select throws_ok(
  $$ update app.memberships set status = 'LEFT' where role = 'OWNER' $$,
  '23514', null,
  'Anëtarësia nuk mbyllet pa datë përfundimi'
);

select throws_ok(
  $$ update app.trees set status = 'PENDING_DELETION' where status = 'ACTIVE' $$,
  '23514', null,
  'Trungu nuk kalon në pritje të fshirjes pa afat'
);

select throws_ok(
  $$ update app.trees set name = repeat('a', 101) $$,
  '23514', null,
  'Emri i trungut mbi 100 karaktere refuzohet'
);

select * from finish();

rollback;
