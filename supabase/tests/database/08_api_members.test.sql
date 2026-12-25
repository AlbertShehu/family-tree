begin;

create extension if not exists pgtap with schema extensions;

select plan(20);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi dhe Besa: Owner. Cena: Viewer. Dritani: jashtë trungut.
\set agim '00000000-0000-0000-0000-000000000001'
\set besa '00000000-0000-0000-0000-000000000002'
\set cena '00000000-0000-0000-0000-000000000003'
\set dritan '00000000-0000-0000-0000-000000000004'
\set trungu '00000000-0000-0000-0000-0000000000aa'

insert into auth.users (id, email) values
  (:'agim', 'a@example.test'),
  (:'besa', 'b@example.test'),
  (:'cena', 'c@example.test'),
  (:'dritan', 'd@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  (:'agim', 'Agim', 'sq', now()),
  (:'besa', 'Besa', 'sq', now()),
  (:'cena', 'Cena', 'de', now()),
  (:'dritan', 'Dritan', 'en', now());

insert into app.trees (id, name, created_by, updated_by) values
  (:'trungu', 'Familja', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'trungu', :'agim', 'OWNER'),
  (:'trungu', :'besa', 'OWNER'),
  (:'trungu', :'cena', 'VIEWER');

-- 1. Lista e anëtarëve, si përdorues të vërtetë
set local role authenticated;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select coalesce(string_agg(display_name || ':' || role, ','), '') as lista_cena
from api.list_members(:'trungu') \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000004"}';
select coalesce(string_agg(display_name || ':' || role, ','), '') as lista_dritan
from api.list_members(:'trungu') \gset

reset role;

select is(
  :'lista_cena'::text, 'Agim:OWNER,Besa:OWNER,Cena:VIEWER',
  'Viewer-i sheh anëtarët aktivë'
);
select is(:'lista_dritan'::text, '', 'Një i huaj nuk sheh asnjë anëtar');

-- 2. Çfarë nuk lejohet
select throws_ok(
  format('select api.leave_tree(%L)', :'trungu'),
  'P0001', 'tree_not_found',
  'Një i huaj nuk largohet nga një trung ku nuk është'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';

select throws_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'agim'),
  'P0001', 'not_owner',
  'Viewer-i nuk revokon askënd'
);

select throws_ok(
  format('select api.downgrade_self(%L)', :'trungu'),
  'P0001', 'not_owner',
  'Viewer-i nuk ka çfarë të ulë'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';

select throws_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'besa'),
  'P0001', 'target_is_owner',
  'Owner-i nuk e heq një Owner tjetër'
);

select throws_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'dritan'),
  'P0001', 'member_not_found',
  'Nuk revokohet dikush që nuk është anëtar'
);

-- 3. Revokimi
select api.revoke_viewer(:'trungu', :'cena');

select ok(
  (
    select status = 'REVOKED' and ended_at is not null
    from app.memberships
    where user_id = :'cena'
  ),
  'Owner-i i heq qasjen një Viewer-i'
);

-- 4. Kalimi në Viewer dhe Owner-i i fundit
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
select api.downgrade_self(:'trungu');

select is(
  (select role || ':' || status from app.memberships where user_id = :'besa'),
  'VIEWER:ACTIVE',
  'Owner-i kalon vetë në Viewer dhe mbetet anëtar'
);

select is(
  (
    select count(*)::int
    from audit.log
    where table_name = 'memberships'
      and old ->> 'role' = 'OWNER'
      and new ->> 'role' = 'VIEWER'
      and actor_user_id = :'besa'
  ),
  1,
  'Kalimi në Viewer regjistrohet në audit'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';

select throws_ok(
  format('select api.leave_tree(%L)', :'trungu'),
  'P0001', 'last_owner',
  'Owner-i i fundit nuk largohet'
);

select throws_ok(
  format('select api.downgrade_self(%L)', :'trungu'),
  'P0001', 'last_owner',
  'Owner-i i fundit nuk kalon në Viewer'
);

-- 5. Trungu në pritje të fshirjes, me dy Owner dhe dy Viewer
update app.memberships set role = 'OWNER' where user_id = :'besa';
update app.memberships set status = 'ACTIVE', ended_at = null where user_id = :'cena';
insert into app.memberships (tree_id, user_id, role) values (:'trungu', :'dritan', 'VIEWER');

update app.trees
set
  status = 'PENDING_DELETION',
  deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'trungu';

select throws_ok(
  format('select api.leave_tree(%L)', :'trungu'),
  'P0001', 'tree_read_only',
  'Në pritje të fshirjes Owner-i nuk largohet'
);

select throws_ok(
  format('select api.downgrade_self(%L)', :'trungu'),
  'P0001', 'tree_read_only',
  'Në pritje të fshirjes Owner-i nuk kalon në Viewer'
);

select lives_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'dritan'),
  'Në pritje të fshirjes një Viewer mund të revokohet'
);

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select api.leave_tree(:'trungu');

select is(
  (select status from app.memberships where user_id = :'cena'),
  'LEFT',
  'Në pritje të fshirjes Viewer-i mund të largohet'
);

-- 6. Largimi i një Owner-i kur mbetet një tjetër
update app.trees
set
  status = 'ACTIVE',
  deletion_requested_at = null,
  deletion_due_at = null
where id = :'trungu';

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select api.leave_tree(:'trungu');

select results_eq(
  format(
    $$
      select p.display_name, m.role
      from app.memberships as m
      join app.profiles as p on p.user_id = m.user_id
      where m.status = 'ACTIVE' and m.tree_id = %L
    $$,
    :'trungu'
  ),
  $$ values ('Besa', 'OWNER') $$,
  'Owner-i largohet kur mbetet një Owner tjetër'
);

select throws_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'besa'),
  'P0001', 'tree_not_found',
  'Ai që u largua nuk ka më asnjë të drejtë'
);

-- 7. Pa përdorues
set local request.jwt.claims = '';

select throws_ok(
  format('select api.leave_tree(%L)', :'trungu'),
  'P0001', 'not_authenticated',
  'Pa përdorues nuk largohet askush'
);

select throws_ok(
  format('select api.revoke_viewer(%L, %L)', :'trungu', :'besa'),
  'P0001', 'not_authenticated',
  'Pa përdorues nuk revokohet askush'
);

select * from finish();

rollback;
