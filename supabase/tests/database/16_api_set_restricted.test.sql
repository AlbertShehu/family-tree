begin;

create extension if not exists pgtap with schema extensions;

select plan(22);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi: Owner te trungu A
--   Cena: Viewer te trungu A
--   Dritani: Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test'),
  ('00000000-0000-0000-0000-000000000004', 'd@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000003', 'Cena', 'de', now()),
  ('00000000-0000-0000-0000-000000000004', 'Dritan', 'en', now());

insert into app.trees (id, name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000aa', 'Trungu A',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000bb', 'Trungu B',
   '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000004');

insert into app.memberships (tree_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 'OWNER'),
  ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000003', 'VIEWER'),
  ('00000000-0000-0000-0000-0000000000bb', '00000000-0000-0000-0000-000000000004', 'OWNER');

-- Gjoni ka vdekur, prandaj pa kufizim Viewer-i e sheh të plotë
insert into app.persons (
  id, tree_id, first_name, life_status, biography, created_by, updated_by
) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000aa', 'Gjon',
   'DECEASED', 'Biografia',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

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

-- Kthen versionin ose kodin e gabimit
create function pg_temp.kufizo(
  p_restricted boolean,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa',
  p_person_id uuid default '00000000-0000-0000-0000-0000000000f1'
)
returns text
language plpgsql
as $$
begin
  return api.set_restricted(p_tree_id, p_person_id, p_restricted);
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- 1. Kush e ndryshon
select pg_temp.hyr();
select is(pg_temp.kufizo(true), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.kufizo(true), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.kufizo(true), 'tree_not_found', 'I huaji refuzohet');
select is(
  pg_temp.kufizo(true, '00000000-0000-0000-0000-0000000000bb'),
  'person_not_found', 'Personi i një trungu tjetër nuk gjendet'
);

-- 2. Ndezja, si një përdorues i vërtetë. Viewer-i e sheh menjëherë ndryshimin.
set local role authenticated;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select coalesce(biography, 'e fshehur') as para
from app.visible_person('00000000-0000-0000-0000-0000000000aa') \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select api.set_restricted(
  '00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-0000000000f1', true
) as versioni \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select coalesce(biography, 'e fshehur') as pas
from app.visible_person('00000000-0000-0000-0000-0000000000aa') \gset

reset role;

select is(:'para'::text, 'Biografia', 'Para kufizimit Viewer-i sheh biografinë');
select is(:'versioni'::int, 2, 'Kufizimi e rrit versionin');
select is(:'pas'::text, 'e fshehur', 'Pas kufizimit Viewer-i nuk e sheh më biografinë');

select results_eq(
  $$
    select actor_user_id, old ->> 'restricted_by_owner', new ->> 'restricted_by_owner'
    from audit.log
    where table_name = 'persons' and operation = 'UPDATE' and row_id = '00000000-0000-0000-0000-0000000000f1'
  $$,
  $$ values ('00000000-0000-0000-0000-000000000001'::uuid, 'false', 'true') $$,
  'Kufizimi regjistrohet në audit me përdoruesin e saktë'
);

-- 3. Përsëritja dhe fikja
select pg_temp.hyr(1);
select is(pg_temp.kufizo(true), '2', 'Ndezja e dytë nuk ndryshon asgjë');
select is(pg_temp.kufizo(null), 'invalid_person_data', 'Vlera që mungon refuzohet');
select is(pg_temp.kufizo(false), '3', 'Owner-i e fik kufizimin e vet');
select is(
  (select restricted_by_owner from app.persons where id = '00000000-0000-0000-0000-0000000000f1'),
  false, 'Kufizimi është fikur'
);

-- 4. Kufizimi nga operatori nuk anashkalohet
update app.persons
set restricted_by_operator = true
where id = '00000000-0000-0000-0000-0000000000f1';

select is(pg_temp.kufizo(true), 'person_restricted', 'Ndezja refuzohet kur ka kufizuar operatori');
select is(pg_temp.kufizo(false), 'person_restricted', 'Fikja refuzohet kur ka kufizuar operatori');
select is(
  (select restricted_by_operator from app.persons where id = '00000000-0000-0000-0000-0000000000f1'),
  true, 'Kufizimi nga operatori mbetet'
);

update app.persons
set restricted_by_operator = false
where id = '00000000-0000-0000-0000-0000000000f1';

-- 5. Trungu në pritje të fshirjes (FR-84)
update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = '00000000-0000-0000-0000-0000000000aa';

select is(pg_temp.kufizo(true), '6', 'Gjatë pritjes kufizimi ndizet');
select is(pg_temp.kufizo(false), 'tree_read_only', 'Gjatë pritjes kufizimi nuk fiket');
select is(
  (select restricted_by_owner from app.persons where id = '00000000-0000-0000-0000-0000000000f1'),
  true, 'Kufizimi mbetet i ndezur'
);

-- Përjashtimet e Fazës 1 mbeten siç ishin
select lives_ok(
  $$ select app.require_writable('00000000-0000-0000-0000-0000000000aa', 'revoke_viewer') $$,
  'Heqja e një Viewer-i lejohet ende gjatë pritjes'
);
select throws_ok(
  $$ select app.require_writable('00000000-0000-0000-0000-0000000000aa', 'rename_tree') $$,
  'P0001', 'tree_read_only', 'Riemërtimi refuzohet ende gjatë pritjes'
);

update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = '00000000-0000-0000-0000-0000000000aa';

-- 6. Koshi
insert into app.delete_operations (id, tree_id, actor_user_id) values
  ('00000000-0000-0000-0000-00000000d0aa', '00000000-0000-0000-0000-0000000000aa',
   '00000000-0000-0000-0000-000000000001');
update app.persons
set deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0aa'
where id = '00000000-0000-0000-0000-0000000000f1';

select is(pg_temp.kufizo(false), 'person_in_trash', 'Personi në kosh nuk ndryshohet');
select is(
  pg_temp.kufizo(true, p_person_id => '00000000-0000-0000-0000-0000000000f9'),
  'person_not_found', 'Personi që nuk ekziston nuk gjendet'
);

select * from finish();

rollback;
