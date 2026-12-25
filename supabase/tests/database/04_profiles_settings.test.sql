begin;

create extension if not exists pgtap with schema extensions;

select plan(12);

-- Dy përdorues sintetikë, që zhduken me rollback
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000002', 'b@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000002', 'Besa', 'de', now());

-- Leximi nën RLS. Lexojmë si authenticated, e ruajmë rezultatin me \gset
-- dhe e kontrollojmë pasi kthehemi te roli i testit.
set local role authenticated;

select coalesce(string_agg(display_name, ',' order by display_name), '') as pa_jwt
from app.profiles \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';

select coalesce(string_agg(display_name, ',' order by display_name), '') as me_jwt
from app.profiles \gset

reset role;

select is(:'me_jwt'::text, 'Agim', 'Përdoruesi sheh vetëm profilin e vet');

select is(:'pa_jwt'::text, '', 'Pa përdorues nuk shihet asnjë profil');

select ok(
  not has_column_privilege('authenticated', 'app.profiles', 'age_confirmed_at', 'SELECT'),
  'age_confirmed_at nuk lexohet nga përdoruesit'
);

select ok(
  not has_any_column_privilege('authenticated', 'app.settings', 'SELECT'),
  'settings nuk lexohet nga përdoruesit'
);

-- Emri i shfaqur
select throws_ok(
  $$ update app.profiles set display_name = '' $$,
  '23514', null,
  'Emri bosh refuzohet'
);

select throws_ok(
  $$ update app.profiles set display_name = ' Agim' $$,
  '23514', null,
  'Emri me hapësirë në fillim refuzohet'
);

select lives_ok(
  $$ update app.profiles set display_name = repeat('a', 80) $$,
  'Emri me 80 karaktere pranohet'
);

select throws_ok(
  $$ update app.profiles set display_name = repeat('a', 81) $$,
  '23514', null,
  'Emri me 81 karaktere refuzohet'
);

-- Gjuha
select throws_ok(
  $$ update app.profiles set language = 'fr' $$,
  '23514', null,
  'Një gjuhë jashtë sq, de dhe en refuzohet'
);

-- Lidhja me llogarinë
select throws_ok(
  $$
    insert into app.profiles (user_id, display_name, language, age_confirmed_at)
    values ('00000000-0000-0000-0000-000000000003', 'Pa llogari', 'sq', now())
  $$,
  '23503', null,
  'Profili pa llogari refuzohet'
);

select throws_ok(
  $$ delete from auth.users where id = '00000000-0000-0000-0000-000000000001' $$,
  '23503', null,
  'Llogaria me profil nuk fshihet drejtpërdrejt'
);

-- Kufijtë
select is(
  (select value from app.settings where key = 'max_owned_trees'),
  3,
  'Kufiri i trungjeve si Owner është 3 (P-09)'
);

select * from finish();

rollback;
