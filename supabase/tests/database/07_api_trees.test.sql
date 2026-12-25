begin;

create extension if not exists pgtap with schema extensions;

select plan(15);

-- Të dhëna sintetike, që zhduken me rollback. Dritani nuk ka profil.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000002', 'b@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test'),
  ('00000000-0000-0000-0000-000000000004', 'd@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000002', 'Besa', 'sq', now()),
  ('00000000-0000-0000-0000-000000000003', 'Cena', 'de', now());

-- 1. Agimi krijon një trung, si një përdorues i vërtetë
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';

select api.create_tree('  Familja ') as familja \gset
select string_agg(name || ':' || role || ':' || status, ',') as trungjet_agim
from api.my_trees() \gset

reset role;

select is(
  :'trungjet_agim'::text, 'Familja:OWNER:ACTIVE',
  'Krijuesi bëhet Owner dhe e sheh trungun'
);

select results_eq(
  format(
    $$
      select table_name, actor_user_id
      from audit.log
      where operation = 'INSERT' and tree_id = %L
      order by at
    $$,
    :'familja'
  ),
  $$
    values
      ('trees', '00000000-0000-0000-0000-000000000001'::uuid),
      ('memberships', '00000000-0000-0000-0000-000000000001'::uuid)
  $$,
  'Krijimi regjistrohet në audit me përdoruesin e saktë'
);

select throws_ok(
  $$ select api.create_tree('   ') $$,
  'P0001', 'invalid_tree_name',
  'Emri vetëm me hapësira refuzohet'
);

-- 2. Kufiri i P-09
select api.create_tree('Dy');
select api.create_tree('Tre');

select throws_ok(
  $$ select api.create_tree('Katër') $$,
  'P0001', 'owner_limit',
  'Trungu i katërt si Owner refuzohet'
);

-- Besa bëhet Viewer te të tri trungjet
insert into app.memberships (tree_id, user_id, role)
select id, '00000000-0000-0000-0000-000000000002', 'VIEWER'
from app.trees
where created_by = '00000000-0000-0000-0000-000000000001';

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';

select lives_ok(
  $$ select api.create_tree('Besa') $$,
  'Anëtarësitë si Viewer nuk numërohen te kufiri'
);

update app.settings set value = 1 where key = 'max_owned_trees';

select throws_ok(
  $$ select api.create_tree('Besa 2') $$,
  'P0001', 'owner_limit',
  'Kufiri lexohet nga settings'
);

-- 3. Riemërtimi
select throws_ok(
  format('select api.rename_tree(%L, %L)', :'familja', 'E Besës'),
  'P0001', 'not_owner',
  'Viewer-i nuk e riemërton trungun'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';

select throws_ok(
  format('select api.rename_tree(%L, %L)', :'familja', 'E Cenës'),
  'P0001', 'tree_not_found',
  'Një i huaj nuk mëson as që trungu ekziston'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select api.rename_tree(:'familja', ' Familja e Re ');

select is(
  (select name from app.trees where id = :'familja'),
  'Familja e Re',
  'Owner-i e riemërton trungun'
);

select throws_ok(
  format('select api.rename_tree(%L, repeat(%L, 101))', :'familja', 'a'),
  'P0001', 'invalid_tree_name',
  'Emri i ri mbi 100 karaktere refuzohet'
);

-- 4. Trungu në pritje të fshirjes
update app.trees
set
  status = 'PENDING_DELETION',
  deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'familja';

select throws_ok(
  format('select api.rename_tree(%L, %L)', :'familja', 'Tjetër'),
  'P0001', 'tree_read_only',
  'Në pritje të fshirjes trungu nuk riemërtohet'
);

update app.trees set status = 'DELETING' where id = :'familja';

select throws_ok(
  format('select api.rename_tree(%L, %L)', :'familja', 'Tjetër'),
  'P0001', 'tree_not_found',
  'Trungu DELETING nuk ekziston më për përdoruesit'
);

-- 5. Pa profil dhe pa përdorues
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000004"}';

select throws_ok(
  $$ select api.create_tree('Pa profil') $$,
  'P0001', 'profile_not_found',
  'Pa profil nuk krijohet trung'
);

set local request.jwt.claims = '';

select throws_ok(
  $$ select api.create_tree('Askush') $$,
  'P0001', 'not_authenticated',
  'Pa përdorues nuk krijohet trung'
);

select throws_ok(
  format('select api.rename_tree(%L, %L)', :'familja', 'Askush'),
  'P0001', 'not_authenticated',
  'Pa përdorues nuk riemërtohet trung'
);

select * from finish();

rollback;
