begin;

create extension if not exists pgtap with schema extensions;

select plan(20);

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

-- Trungu A: Gjoni (1) dhe Dilja (2), me fëmijët Luani (3) dhe Vera (4). Marta (5) është
-- nëna e Artës (6), pa bashkim. Pali (9) është në trungun B.
create function pg_temp.p(p_nr integer)
returns uuid
language sql
strict
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p(nr), tree::uuid, emri, :'agim', :'agim'
from (values
  (1, :'a', 'Gjon'), (2, :'a', 'Dile'), (3, :'a', 'Luan'), (4, :'a', 'Vera'), (5, :'a', 'Marta'),
  (6, :'a', 'Arta'), (9, :'b', 'Pal')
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

-- Kthen 'ok' ose kodin e gabimit
create function pg_temp.fshi(
  p_union_id uuid, p_version integer, p_link_count integer,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  perform api.delete_union(p_tree_id, p_union_id, p_version, p_link_count);
  return 'ok';
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- u1 ka tri lidhje aktive dhe një në kosh. u2 (Gjoni me Martën) ka një lidhje.
\set u1 '00000000-0000-0000-0000-0000000000c1'
\set u2 '00000000-0000-0000-0000-0000000000c2'
insert into app.unions (id, tree_id, partner_a_id, partner_b_id, created_by, updated_by) values
  (:'u1', :'a', pg_temp.p(1), pg_temp.p(2), :'agim', :'agim'),
  (:'u2', :'a', pg_temp.p(1), pg_temp.p(5), :'agim', :'agim');

insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, union_id, deleted_at, delete_op_id,
  created_by, updated_by
)
select
  :'a', pg_temp.p(prindi), pg_temp.p(femija), 'GENETIC', 'CONFIRMED', bashkimi::uuid,
  case when ne_kosh then now() end, case when ne_kosh then :'op'::uuid end, :'agim', :'agim'
from (values
  (1, 3, :'u1', false), (2, 3, :'u1', false), (1, 4, :'u1', false), (2, 4, :'u1', true),
  (1, 6, :'u2', false), (5, 6, null, false)
) as v (prindi, femija, bashkimi, ne_kosh);

-- 1. Kush fshin
select pg_temp.hyr();
select is(pg_temp.fshi(:'u1', 1, 3), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.fshi(:'u1', 1, 3), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.fshi(:'u1', 1, 3), 'tree_not_found', 'I huaji refuzohet');
select is(pg_temp.fshi(:'u1', 1, 3, :'b'), 'union_not_found', 'As përmes trungut të vet');

-- 2. Versioni dhe numri i lidhjeve që pa Owner-i
select pg_temp.hyr(1);
select is(pg_temp.fshi(:'u1', 2, 3), 'version_conflict', 'Versioni i gabuar refuzohet');
select is(pg_temp.fshi(:'u1', null, 3), 'version_conflict', 'Versioni që mungon refuzohet');
select is(pg_temp.fshi(:'u1', 1, 2), 'version_conflict', 'Numri tjetër i lidhjeve refuzohet');
select is(pg_temp.fshi(:'u1', 1, 4), 'version_conflict', 'Lidhja në kosh nuk numërohet');
select is(pg_temp.fshi(:'u1', 1, null), 'version_conflict', 'Numri që mungon refuzohet');

-- 3. Kufizimi nga operatori dhe trungu në pritje
update app.persons set restricted_by_operator = true where id = pg_temp.p(2);
select is(pg_temp.fshi(:'u1', 1, 3), 'person_restricted', 'Partneri i kufizuar e ndalon');
update app.persons set restricted_by_operator = (id = pg_temp.p(4)) where tree_id = :'a';
select is(pg_temp.fshi(:'u1', 1, 3), 'union_child_restricted', 'Edhe një fëmijë i vetëm e ndalon');
select is(
  (select count(*)::int from app.parent_child where union_id = :'u1' and deleted_at is null),
  3, 'Refuzimi nuk ndryshon asnjë lidhje'
);
update app.persons set restricted_by_operator = false where tree_id = :'a';

update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.fshi(:'u1', 1, 3), 'tree_read_only', 'Gjatë pritjes nuk fshihet');
update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = :'a';

-- 4. Fshirja, si një përdorues i vërtetë
set local role authenticated;
select api.delete_union(:'a', :'u1', 1, 3) as operacioni \gset
reset role;

select is(
  (
    select row(u.delete_op_id, u.updated_by, o.actor_user_id)::text
    from app.unions as u
    join app.delete_operations as o on o.id = u.delete_op_id
    where u.id = :'u1' and u.deleted_at is not null
  ),
  format('(%s,%s,%s)', :'operacioni', :'agim', :'agim'), 'Bashkimi është në kosh, me operacionin e kthyer'
);
select results_eq(
  format(
    'select count(*)::int, count(union_id)::int, min(version), max(version) from app.parent_child
     where parent_id in (pg_temp.p(1), pg_temp.p(2)) and child_id in (pg_temp.p(3), pg_temp.p(4))
       and deleted_at is null'
  ),
  'values (3, 0, 2, 2)', 'Tri lidhjet mbeten aktive, pa bashkim dhe me version të ri'
);
select is(
  (select union_id from app.parent_child where child_id = pg_temp.p(6) and parent_id = pg_temp.p(1)),
  :'u2'::uuid, 'Lidhja e bashkimit tjetër nuk preket'
);
select is(
  (
    select count(*)::int from audit.log
    where table_name = 'parent_child' and operation = 'UPDATE' and actor_user_id = :'agim'
      and old ->> 'union_id' = :'u1' and new ->> 'union_id' is null
  ),
  3, 'Audit-i ka një rresht për çdo lidhje'
);

-- 5. Pas fshirjes
select is(pg_temp.fshi(:'u1', 2, 0), 'union_in_trash', 'Nuk fshihet dy herë');
select is(pg_temp.fshi(pg_temp.p(1), 1, 0), 'union_not_found', 'Bashkimi që nuk ekziston');
select lives_ok(
  format('select api.create_union(%L, pg_temp.p(1), pg_temp.p(2), ''MARRIAGE'')', :'a'),
  'I njëjti çift bashkohet përsëri'
);

select * from finish();

rollback;