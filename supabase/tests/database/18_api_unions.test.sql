begin;

create extension if not exists pgtap with schema extensions;

select plan(33);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1): Owner te trungu A
--   Cena (3): Viewer te trungu A
--   Dritani (4): Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test'),
  ('00000000-0000-0000-0000-000000000004', 'd@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000003', 'Cena', 'de', now()),
  ('00000000-0000-0000-0000-000000000004', 'Dritan', 'en', now());

\set agim '00000000-0000-0000-0000-000000000001'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set op '00000000-0000-0000-0000-00000000d0aa'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000003', 'VIEWER'),
  (:'b', '00000000-0000-0000-0000-000000000004', 'OWNER');

insert into app.delete_operations (id, tree_id, actor_user_id) values (:'op', :'a', :'agim');

-- Gjoni (1), Dilja (2), Marta (3), Luani (4) në trungun A. Pali (9) në trungun B.
create function pg_temp.p(p_nr integer)
returns uuid
language sql
strict
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p(nr), tree::uuid, emri, :'agim', :'agim'
from (values
  (1, :'a', 'Gjon'), (2, :'a', 'Dile'), (3, :'a', 'Marta'), (4, :'a', 'Luan'), (9, :'b', 'Pal')
) as v (nr, tree, emri);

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

-- Bashkimi aktiv i një çifti, në çdo rend
create function pg_temp.u(p_1 integer, p_2 integer)
returns app.unions
language sql
as $$
  select *
  from app.unions
  where partner_a_id = least(pg_temp.p(p_1), pg_temp.p(p_2))
    and partner_b_id = greatest(pg_temp.p(p_1), pg_temp.p(p_2))
    and deleted_at is null;
$$;

-- Kthen 'ok' ose kodin e gabimit
create function pg_temp.krijo(
  p_1 integer, p_2 integer, p_type text default 'MARRIAGE',
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  perform api.create_union(p_tree_id, pg_temp.p(p_1), pg_temp.p(p_2), p_type);
  return 'ok';
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Kthen versionin ose kodin e gabimit
create function pg_temp.ndrysho(
  p_union_id uuid, p_version integer, p_type text,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  return api.update_union(p_tree_id, p_union_id, p_version, p_type);
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- 1. Kush krijon
select pg_temp.hyr();
select is(pg_temp.krijo(1, 2), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.krijo(1, 2), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.krijo(1, 2), 'tree_not_found', 'I huaji refuzohet');
select is(pg_temp.krijo(1, 9, p_tree_id => :'b'), 'person_not_found', 'Personi i trungut tjetër nuk gjendet');

-- 2. Krijimi
select pg_temp.hyr(1);
select is(pg_temp.krijo(2, 1), 'ok', 'Owner-i krijon një bashkim');
select is(
  (select row(tree_id, type, version, created_by, updated_by)::text from pg_temp.u(1, 2)),
  format('(%s,MARRIAGE,1,%s,%s)', :'a', :'agim', :'agim'),
  'Ruhen trungu, lloji dhe autori'
);
select is(pg_temp.krijo(1, 2), 'union_exists', 'I njëjti çift refuzohet, edhe me rend tjetër');
select is(pg_temp.krijo(1, 3, 'PARTNERSHIP'), 'ok', 'I njëjti person ka një bashkim të dytë');
select is(pg_temp.krijo(1, 1), 'invalid_union_data', 'Askush nuk është partner me veten');
select is(pg_temp.krijo(3, 4, 'WEDDING'), 'invalid_union_data', 'Lloji jashtë fjalorit refuzohet');
select is(pg_temp.krijo(3, 4, null), 'invalid_union_data', 'Lloji që mungon refuzohet');
select is(pg_temp.krijo(1, 9), 'person_not_found', 'Partneri nga trungu tjetër nuk gjendet');
select is(pg_temp.krijo(1, null), 'person_not_found', 'Partneri që mungon nuk gjendet');

-- 3. Ndryshimi
select id as u from pg_temp.u(1, 2) \gset

select is(pg_temp.ndrysho(:'u', 1, 'UNKNOWN'), '2', 'Lloji ndryshon, dhe versioni rritet');
select is(pg_temp.ndrysho(:'u', 2, 'UNKNOWN'), '2', 'Pa ndryshim versioni mbetet');
select is(pg_temp.ndrysho(:'u', 1, 'MARRIAGE'), 'version_conflict', 'Versioni i vjetër refuzohet');
select is(pg_temp.ndrysho(:'u', null, 'MARRIAGE'), 'version_conflict', 'Versioni që mungon refuzohet');
select is(pg_temp.ndrysho(:'u', 2, 'WEDDING'), 'invalid_union_data', 'Lloji i gabuar refuzohet');
select is(pg_temp.ndrysho(:'u', 2, null), 'invalid_union_data', 'Lloji nuk zbrazet');
select is(pg_temp.ndrysho(pg_temp.p(1), 1, 'MARRIAGE'), 'union_not_found', 'Bashkimi që nuk ekziston');

select results_eq(
  format(
    'select operation, actor_user_id, new ->> ''type'' from audit.log where row_id = %L order by operation',
    :'u'
  ),
  format('values (''INSERT'', %L::uuid, ''MARRIAGE''), (''UPDATE'', %L, ''UNKNOWN'')', :'agim', :'agim'),
  'Audit-i ka krijimin dhe vetëm një ndryshim'
);

select pg_temp.hyr();
select is(pg_temp.ndrysho(:'u', 2, 'MARRIAGE'), 'not_authenticated', 'Ndryshimi pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.ndrysho(:'u', 2, 'MARRIAGE'), 'not_owner', 'Viewer-i nuk ndryshon');
select pg_temp.hyr(4);
select is(
  pg_temp.ndrysho(:'u', 2, 'MARRIAGE', :'b'),
  'union_not_found', 'Bashkimi nuk gjendet përmes një trungu tjetër'
);
select pg_temp.hyr(1);

-- 4. Personi i kufizuar: operatori e ndalon, Owner-i jo
update app.persons set restricted_by_operator = true where id = pg_temp.p(2);
select is(pg_temp.krijo(4, 2), 'person_restricted', 'Personi i kufizuar nga operatori nuk bashkohet');
select is(pg_temp.ndrysho(:'u', 2, 'MARRIAGE'), 'person_restricted', 'As bashkimi i tij nuk ndryshon');

update app.persons
set restricted_by_operator = false, restricted_by_owner = true
where id = pg_temp.p(2);
select is(pg_temp.ndrysho(:'u', 2, 'MARRIAGE'), '3', 'Kufizimi nga Owner-i nuk e ndalon');

-- 5. Trungu në pritje të fshirjes
update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.krijo(3, 4), 'tree_read_only', 'Gjatë pritjes nuk krijohet');
select is(pg_temp.ndrysho(:'u', 3, 'UNKNOWN'), 'tree_read_only', 'Gjatë pritjes nuk ndryshohet');
update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = :'a';

-- 6. Koshi
update app.unions set deleted_at = now(), delete_op_id = :'op' where id = :'u';
select is(pg_temp.ndrysho(:'u', 4, 'UNKNOWN'), 'union_in_trash', 'Bashkimi në kosh nuk ndryshohet');
select is(pg_temp.krijo(1, 2), 'ok', 'Çifti në kosh bashkohet përsëri');

update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p(4);
select is(pg_temp.krijo(3, 4), 'person_in_trash', 'Personi në kosh nuk bashkohet');

-- 7. Si një përdorues i vërtetë, me të drejtat e authenticated
select pg_temp.p(2) as dilja, pg_temp.p(3) as marta \gset
set local role authenticated;
select api.create_union(:'a', :'dilja', :'marta', 'UNKNOWN') is not null as krijuar \gset
reset role;
select ok(:'krijuar', 'authenticated e thërret funksionin');

select * from finish();

rollback;