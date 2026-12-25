begin;

create extension if not exists pgtap with schema extensions;

select plan(14);

-- Tre llogari sintetike pa profil, që zhduken me rollback
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000002', 'b@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test');

-- 1. Agimi e plotëson profilin, si një përdorues i vërtetë
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';

select count(*) as para from api.my_profile() \gset
select api.complete_profile('  Agim ', 'sq', true);
select display_name || ':' || language as pas from api.my_profile() \gset

reset role;

select is(:'para'::text, '0', 'Pa profil, my_profile nuk kthen asgjë');
select is(:'pas'::text, 'Agim:sq', 'Profili ruhet, me emrin pa hapësira anash');

select ok(
  (
    select age_confirmed_at = now()
    from app.profiles
    where user_id = '00000000-0000-0000-0000-000000000001'
  ),
  'Ruhet koha e deklaratës 18+'
);

select throws_ok(
  $$ select api.complete_profile('Agim', 'sq', true) $$,
  'P0001', 'profile_exists',
  'Profili plotësohet vetëm një herë'
);

-- 2. Vlerat e gabuara, si Besa
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';

select throws_ok(
  $$ select api.complete_profile('Besa', 'sq', false) $$,
  'P0001', 'age_not_confirmed',
  'Pa deklaratën 18+ profili refuzohet'
);

select throws_ok(
  $$ select api.complete_profile('Besa', 'sq', null) $$,
  'P0001', 'age_not_confirmed',
  'Deklarata që mungon trajtohet si jo'
);

select throws_ok(
  $$ select api.complete_profile('   ', 'sq', true) $$,
  'P0001', 'invalid_display_name',
  'Emri vetëm me hapësira refuzohet'
);

select throws_ok(
  $$ select api.complete_profile('Besa', 'fr', true) $$,
  'P0001', 'invalid_language',
  'Gjuha që nuk mbështetet refuzohet'
);

select throws_ok(
  $$ select api.update_display_name('Besa') $$,
  'P0001', 'profile_not_found',
  'Pa profil nuk ka çfarë të ndryshohet'
);

-- 3. Ndryshimet prekin vetëm profilin e vet
select api.complete_profile('Besa', 'de', true);
select api.update_display_name('Besa Re');
select api.update_language('en');

select results_eq(
  $$
    select display_name, language
    from app.profiles
    where user_id in (
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000002'
    )
    order by user_id
  $$,
  $$ values ('Agim', 'sq'), ('Besa Re', 'en') $$,
  'Ndryshohet vetëm profili i përdoruesit të kyçur'
);

select throws_ok(
  $$ select api.update_display_name(repeat('a', 81)) $$,
  'P0001', 'invalid_display_name',
  'Emri i ri mbi 80 karaktere refuzohet'
);

-- 4. Me një trung të përbashkët, my_profile kthen ende vetëm profilin tim
insert into app.trees (id, name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000aa', 'Përbashkët',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

insert into app.memberships (tree_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000002', 'VIEWER');

set local role authenticated;
select string_agg(display_name, ',') as profili_im from api.my_profile() \gset
reset role;

select is(:'profili_im'::text, 'Besa Re', 'my_profile nuk kthen anëtarët e tjerë');

-- 5. Pa përdorues
set local request.jwt.claims = '';

select throws_ok(
  $$ select api.complete_profile('Askush', 'sq', true) $$,
  'P0001', 'not_authenticated',
  'Pa përdorues nuk krijohet profil'
);

select throws_ok(
  $$ select api.update_language('de') $$,
  'P0001', 'not_authenticated',
  'Pa përdorues nuk ndryshohet profil'
);

select * from finish();

rollback;
