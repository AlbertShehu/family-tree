begin;

create extension if not exists pgtap with schema extensions;

select plan(23);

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

-- Trungu A: Gjoni (1) dhe Dilja (2) janë çift, me fëmijët Luani (3) dhe Vera (4).
-- Marta (5) është e lidhur vetëm me Artën (6). Pali (9) është në trungun B.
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
  p_nr integer, p_version integer, p_connection_count integer,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  perform api.delete_person(p_tree_id, pg_temp.p(p_nr), p_version, p_connection_count);
  return 'ok';
exception
  when raise_exception then return sqlerrm;
end;
$$;

\set u '00000000-0000-0000-0000-0000000000c1'
insert into app.unions (id, tree_id, partner_a_id, partner_b_id, created_by, updated_by) values
  (:'u', :'a', pg_temp.p(1), pg_temp.p(2), :'agim', :'agim');

-- Gjoni ka katër lidhje aktive: bashkimin, dy fëmijët dhe një prind (Pali i vjetër, 7).
-- Lidhja e tij me Artën ishte fshirë më parë veçmas.
insert into app.persons (id, tree_id, first_name, created_by, updated_by) values
  (pg_temp.p(7), :'a', 'Pal', :'agim', :'agim');

insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, union_id, deleted_at, delete_op_id,
  created_by, updated_by
)
select
  :'a', pg_temp.p(prindi), pg_temp.p(femija), 'GENETIC', 'CONFIRMED', bashkimi::uuid,
  case when ne_kosh then now() end, case when ne_kosh then :'op'::uuid end, :'agim', :'agim'
from (values
  (1, 3, :'u', false), (1, 4, :'u', false), (7, 1, null, false), (1, 6, null, true),
  (2, 3, :'u', false), (2, 4, null, false), (5, 6, null, false)
) as v (prindi, femija, bashkimi, ne_kosh);

-- 1. Kush fshin
select pg_temp.hyr();
select is(pg_temp.fshi(1, 1, 4), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.fshi(1, 1, 4), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.fshi(1, 1, 4), 'tree_not_found', 'I huaji refuzohet');
select is(pg_temp.fshi(1, 1, 4, :'b'), 'person_not_found', 'As përmes trungut të vet');

-- 2. Versioni dhe numri i lidhjeve dhe bashkimeve që pa Owner-i
select pg_temp.hyr(1);
select is(pg_temp.fshi(1, 2, 4), 'version_conflict', 'Versioni i gabuar refuzohet');
select is(pg_temp.fshi(1, null, 4), 'version_conflict', 'Versioni që mungon refuzohet');
select is(pg_temp.fshi(1, 1, 3), 'version_conflict', 'Numri tjetër refuzohet');
select is(pg_temp.fshi(1, 1, 5), 'version_conflict', 'Lidhja në kosh nuk numërohet');
select is(pg_temp.fshi(1, 1, null), 'version_conflict', 'Numri që mungon refuzohet');

-- 3. Kufizimi nga operatori: i vetë personit dhe i çdo të afërmi
create function pg_temp.kufizo(p_nr integer)
returns void
language sql
as $$
  update app.persons
  set restricted_by_operator = (id = pg_temp.p(p_nr))
  where tree_id = '00000000-0000-0000-0000-0000000000aa'
    and restricted_by_operator is distinct from (id = pg_temp.p(p_nr));
$$;

select pg_temp.kufizo(1);
select is(pg_temp.fshi(1, 2, 4), 'person_restricted', 'Personi i kufizuar nuk fshihet');
select pg_temp.kufizo(2);
select is(pg_temp.fshi(1, 3, 4), 'relative_restricted', 'Partneri i kufizuar e ndalon');
select pg_temp.kufizo(4);
select is(pg_temp.fshi(1, 3, 4), 'relative_restricted', 'Fëmija i kufizuar e ndalon');
select pg_temp.kufizo(7);
select is(pg_temp.fshi(1, 3, 4), 'relative_restricted', 'Prindi i kufizuar e ndalon');
select is(
  (select count(*)::int from app.persons where tree_id = :'a' and deleted_at is not null),
  0, 'Refuzimi nuk fshin asgjë'
);
-- Arta është e afërm vetëm përmes një lidhjeje në kosh, prandaj nuk e ndalon
select pg_temp.kufizo(6);

-- 4. Trungu në pritje të fshirjes
update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.fshi(1, 3, 4), 'tree_read_only', 'Gjatë pritjes nuk fshihet');
update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = :'a';

-- 5. Fshirja, si një përdorues i vërtetë
select pg_temp.p(1) as gjoni \gset
set local role authenticated;
select api.delete_person(:'a', :'gjoni', 3, 4) as operacioni \gset
reset role;

select results_eq(
  format(
    $$
      select 'persons', count(*)::int from app.persons where delete_op_id = %1$L
      union all
      select 'unions', count(*)::int from app.unions where delete_op_id = %1$L
      union all
      select 'parent_child', count(*)::int from app.parent_child where delete_op_id = %1$L
    $$,
    :'operacioni'
  ),
  $$ values ('persons', 1), ('unions', 1), ('parent_child', 3) $$,
  'Një operacion i vetëm: personi, bashkimi dhe tri lidhjet'
);
select is(
  (select row(tree_id, actor_user_id, restored_at)::text from app.delete_operations where id = :'operacioni'),
  format('(%s,%s,)', :'a', :'agim'), 'Operacioni ka trungun dhe autorin'
);
select is(
  (select delete_op_id from app.parent_child where parent_id = pg_temp.p(1) and child_id = pg_temp.p(6)),
  :'op'::uuid, 'Lidhja e fshirë më parë e ruan operacionin e vet'
);
select results_eq(
  $$
    select child_id, union_id, version
    from app.parent_child
    where parent_id = pg_temp.p(2) and deleted_at is null
    order by child_id
  $$,
  format('values (pg_temp.p(3), %L::uuid, 1), (pg_temp.p(4), null, 1)', :'u'),
  'Lidhjet e Diles mbeten të paprekura, bashkë me grupimin'
);
select is(
  (
    select count(*)::int from audit.log
    where op_id = :'operacioni' and operation = 'UPDATE' and actor_user_id = :'agim'
  ),
  5, 'Audit-i ka një rresht për çdo element, me të njëjtin operacion'
);

-- 6. Pas fshirjes
select is(pg_temp.fshi(1, 4, 0), 'person_in_trash', 'Nuk fshihet dy herë');
select is(pg_temp.fshi(8, 1, 0), 'person_not_found', 'Personi që nuk ekziston');
select is(pg_temp.fshi(2, 3, 2), 'ok', 'Dilja fshihet me dy lidhje, sepse bashkimi është tashmë në kosh');

select * from finish();

rollback;