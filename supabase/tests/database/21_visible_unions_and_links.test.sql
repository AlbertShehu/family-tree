begin;

create extension if not exists pgtap with schema extensions;

select plan(22);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1): Owner te trungu A
--   Besa (2): Viewer te trungu A
--   Cena (3): Owner te trungu B, nuk lidhet me trungun A
--   Dritani (4): është larguar nga trungu A
insert into auth.users (id, email)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, nr || '@example.test'
from generate_series(1, 4) as nr;

insert into app.profiles (user_id, display_name, language, age_confirmed_at)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, 'Emri', 'sq', now()
from generate_series(1, 4) as nr;

\set agim '00000000-0000-0000-0000-000000000001'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set op '00000000-0000-0000-0000-00000000d0aa'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role, status, ended_at) values
  (:'a', :'agim', 'OWNER', 'ACTIVE', null),
  (:'a', '00000000-0000-0000-0000-000000000002', 'VIEWER', 'ACTIVE', null),
  (:'b', '00000000-0000-0000-0000-000000000003', 'OWNER', 'ACTIVE', null),
  (:'a', '00000000-0000-0000-0000-000000000004', 'VIEWER', 'LEFT', now());

insert into app.delete_operations (id, tree_id, actor_user_id) values (:'op', :'a', :'agim');

-- 1. Gjashtë lloje personash. Vetëm i pari është plotësisht i dukshëm për Viewer-in.
create temp table llojet (
  lloji text, i_dukshem boolean, life_status text, vjet integer, nga_owner boolean, nga_operatori boolean
);

insert into llojet values
  ('i vdekur',                       true,  'DECEASED', 90, false, false),
  ('i vdekur, kufizuar nga owner',   false, 'DECEASED', 90, true,  false),
  ('i vdekur, kufizuar nga operatori', false, 'DECEASED', 90, false, true),
  ('i gjallë, i rritur',             false, 'ALIVE',    40, false, false),
  ('i gjallë, i mitur',              false, 'ALIVE',    10, false, false),
  ('i panjohur, i rritur',           false, 'UNKNOWN',  40, false, false);

-- Nga çdo lloj një prind, një partner dhe një fëmijë
create temp table njerez as
select gen_random_uuid() as id, roli, l.*
from llojet as l
cross join unnest(array['prind', 'partner', 'femije']) as roli;

insert into app.persons (
  id, tree_id, first_name, life_status, birth_year, restricted_by_owner, restricted_by_operator,
  created_by, updated_by
)
select
  id, :'a', 'Emri', life_status, extract(year from current_date)::int - vjet, nga_owner, nga_operatori,
  :'agim', :'agim'
from njerez;

-- Çdo prind me çdo partner: 36 bashkime
insert into app.unions (tree_id, partner_a_id, partner_b_id, type, created_by, updated_by)
select :'a', least(x.id, y.id), greatest(x.id, y.id), 'MARRIAGE', :'agim', :'agim'
from njerez as x
join njerez as y on x.roli = 'prind' and y.roli = 'partner';

-- Çdo prind me çdo fëmijë: 36 lidhje, përmes bashkimit me partnerin e vdekur
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, union_id, created_by, updated_by
)
select :'a', x.id, z.id, 'ADOPTIVE', 'POSSIBLE', u.id, :'agim', :'agim'
from njerez as x
join njerez as z on x.roli = 'prind' and z.roli = 'femije'
join njerez as y on y.roli = 'partner' and y.i_dukshem
join app.unions as u
  on u.partner_a_id = least(x.id, y.id) and u.partner_b_id = greatest(x.id, y.id);

-- Çfarë kthejnë funksionet për secilin përdorues
create temp table rezultati (kush text, tabela text, id uuid, rreshti jsonb);
grant insert on rezultati to authenticated;

create function pg_temp.lexo(p_kush text, p_nr integer)
returns void
language plpgsql
as $$
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  insert into rezultati
  select p_kush, 'unions', v.id, to_jsonb(v)
  from app.visible_union('00000000-0000-0000-0000-0000000000aa') as v;
  insert into rezultati
  select p_kush, 'parent_child', v.id, to_jsonb(v)
  from app.visible_link('00000000-0000-0000-0000-0000000000aa') as v;
end;
$$;
grant execute on function pg_temp.lexo(text, integer) to authenticated;

set local role authenticated;
select pg_temp.lexo('owner', 1);
select pg_temp.lexo('viewer', 2);
select pg_temp.lexo('i huaj', 3);
select pg_temp.lexo('i larguar', 4);
reset role;

select results_eq(
  $$ select kush, tabela, count(*)::int from rezultati group by kush, tabela order by kush, tabela $$,
  $$
    values
      ('owner', 'parent_child', 36), ('owner', 'unions', 36),
      ('viewer', 'parent_child', 24), ('viewer', 'unions', 36)
  $$,
  'Matrica ka 144 kombinime. Viewer-i nuk sheh 12 prej tyre, i huaji dhe i larguari asnjë'
);
select results_eq(
  $$
    select f.lloji, count(*)::int
    from app.parent_child as l
    join njerez as f on f.id = l.child_id
    where l.id not in (select r.id from rezultati as r where r.kush = 'viewer')
    group by f.lloji
    order by f.lloji
  $$,
  $$ values ('i vdekur, kufizuar nga operatori', 6), ('i vdekur, kufizuar nga owner', 6) $$,
  'Mungojnë vetëm lidhjet e fëmijëve të kufizuar, me çdo lloj prindi'
);

-- Çdo rresht siç është në tabelë, dhe nëse Viewer-i duhet ta shohë të plotë
create temp table origjinali as
select
  u.id,
  x.i_dukshem and y.i_dukshem as i_dukshem,
  jsonb_build_object(
    'id', u.id, 'tree_id', u.tree_id,
    'partner_a_id', u.partner_a_id, 'partner_b_id', u.partner_b_id
  ) as gjithmone,
  jsonb_build_object('type', 'MARRIAGE') as private
from app.unions as u
join njerez as x on x.id = u.partner_a_id
join njerez as y on y.id = u.partner_b_id
union all
select
  l.id,
  x.i_dukshem and y.i_dukshem,
  jsonb_build_object(
    'id', l.id, 'tree_id', l.tree_id, 'parent_id', l.parent_id, 'child_id', l.child_id
  ),
  jsonb_build_object('type', 'ADOPTIVE', 'certainty', 'POSSIBLE', 'union_id', l.union_id)
from app.parent_child as l
join njerez as x on x.id = l.parent_id
join njerez as y on y.id = l.child_id;

-- Krahasohen vetëm fushat me vlerë: çdo fushë tepër është rrjedhje
select is_empty(
  $$
    select r.tabela, r.rreshti
    from rezultati as r
    left join origjinali as o using (id)
    where r.kush = 'owner'
      and jsonb_strip_nulls(r.rreshti) - 'is_union_masked' is distinct from
        o.gjithmone || o.private || '{"version": 1, "is_masked": false}'
  $$,
  'Owner-i sheh çdo fushë'
);
select is_empty(
  $$
    select r.tabela, r.rreshti
    from rezultati as r
    left join origjinali as o using (id)
    where r.kush = 'viewer' and o.i_dukshem is not true
      and jsonb_strip_nulls(r.rreshti) - 'is_union_masked' is distinct from o.gjithmone || '{"is_masked": true}'
  $$,
  'Kur një person nuk duket i plotë, Viewer-i sheh vetëm që lidhja ekziston'
);
select is_empty(
  $$
    select r.tabela, r.rreshti
    from rezultati as r
    join origjinali as o using (id)
    where r.kush = 'viewer' and o.i_dukshem
      and jsonb_strip_nulls(r.rreshti) - 'is_union_masked' is distinct from
        o.gjithmone || o.private || '{"is_masked": false}'
  $$,
  'Kur të dy duken të plotë, Viewer-i sheh gjithçka përveç versionit'
);
select results_eq(
  $$ select i_dukshem, count(*)::int from origjinali group by i_dukshem order by i_dukshem $$,
  $$ values (false, 70), (true, 2) $$,
  'Vetëm një bashkim dhe një lidhje nga 72 duken të plota'
);
select is_empty(
  $$
    select r.kush, r.rreshti
    from rezultati as r
    where r.tabela = 'parent_child'
      and r.rreshti -> 'is_union_masked' is distinct from r.rreshti -> 'is_masked'
  $$,
  'Bashkimi me një partner të dukshëm fshihet vetëm bashkë me lidhjen'
);

-- 2. Rastet e veçanta. Të gjithë këta kanë vdekur, prandaj asgjë nuk maskohet:
-- Gjoni (1) me Dilen (2), dhe fëmijët Luani (3), Vera (4), Arta (5).
create function pg_temp.p(p_nr integer)
returns uuid
language sql
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, life_status, created_by, updated_by)
select pg_temp.p(nr), :'a', 'Emri', 'DECEASED', :'agim', :'agim'
from generate_series(1, 5) as nr;

\set u '00000000-0000-0000-0000-0000000000c1'
insert into app.unions (id, tree_id, partner_a_id, partner_b_id, created_by, updated_by) values
  (:'u', :'a', pg_temp.p(1), pg_temp.p(2), :'agim', :'agim');

insert into app.parent_child (
  id, tree_id, parent_id, child_id, type, certainty, union_id, deleted_at, delete_op_id,
  created_by, updated_by
)
select
  format('00000000-0000-0000-0000-0000000000e%s', child)::uuid, :'a', pg_temp.p(1), pg_temp.p(child),
  'GENETIC', 'CONFIRMED', bashkimi::uuid,
  case when ne_kosh then now() end, case when ne_kosh then :'op'::uuid end, :'agim', :'agim'
from (values (3, :'u', false), (4, null, false), (5, null, true)) as v (child, bashkimi, ne_kosh);

-- Çfarë sheh dikush te një lidhje ose bashkim: vlerat, ose 'asgjë'
create function pg_temp.lidhja(p_nr integer, p_child integer)
returns text
language plpgsql
as $$
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  return coalesce(
    (
      select concat_ws(' ', v.type, coalesce(right(v.union_id::text, 2), 'pa'), v.is_masked, v.is_union_masked)
      from app.visible_link('00000000-0000-0000-0000-0000000000aa') as v
      where v.id = format('00000000-0000-0000-0000-0000000000e%s', p_child)::uuid
    ),
    'asgjë'
  );
end;
$$;

create function pg_temp.bashkimi(p_nr integer)
returns text
language plpgsql
as $$
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  return coalesce(
    (
      select concat_ws(' ', v.type, v.is_masked)
      from app.visible_union('00000000-0000-0000-0000-0000000000aa') as v
      where v.id = '00000000-0000-0000-0000-0000000000c1'
    ),
    'asgjë'
  );
end;
$$;
grant execute on function pg_temp.lidhja(integer, integer), pg_temp.bashkimi(integer) to authenticated;

set local role authenticated;
select pg_temp.bashkimi(2) as unknown \gset
select pg_temp.lidhja(2, 3) as me_bashkim \gset
select pg_temp.lidhja(2, 4) as pa_bashkim \gset
select pg_temp.lidhja(1, 5) as ne_kosh \gset
reset role;

select is(:'unknown'::text, 'UNKNOWN f', 'UNKNOWN dallohet nga një lloj i fshehur');
select is(:'me_bashkim'::text, 'GENETIC c1 f f', 'Lidhja me bashkim');
select is(:'pa_bashkim'::text, 'GENETIC pa f f', 'Pa bashkim dallohet nga një bashkim i fshehur');
select is(:'ne_kosh'::text, 'asgjë', 'Lidhja në kosh nuk kthehet, as për Owner-in');

-- Dilja është gjallë. Luani (3) është nga bashkimi me të, Vera (4) nuk ka bashkim.
update app.persons set life_status = 'ALIVE' where id = pg_temp.p(2);

set local role authenticated;
select pg_temp.lidhja(2, 3) as me_partner_te_gjalle \gset
select pg_temp.lidhja(2, 4) as pa_partner \gset
select pg_temp.lidhja(1, 3) as owner_partner_i_gjalle \gset
reset role;
update app.persons set life_status = 'DECEASED' where id = pg_temp.p(2);

select is(
  :'me_partner_te_gjalle'::text, 'GENETIC pa f t', 'Bashkimi me një partner të gjallë është i fshehur'
);
select is(
  :'pa_partner'::text, :'me_partner_te_gjalle'::text,
  'Viewer-i nuk dallon cili fëmijë është nga partneri i gjallë'
);
select is(:'owner_partner_i_gjalle'::text, 'GENETIC c1 f f', 'Owner-i e sheh atë bashkim');

-- Dilja është në kosh, por bashkimi ende jo
update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p(2);

set local role authenticated;
select pg_temp.bashkimi(1) as partner_ne_kosh \gset
reset role;

-- Tani vetëm bashkimi është në kosh. Lidhja e Gjonit me Luanin mbetet.
update app.persons set deleted_at = null, delete_op_id = null where id = pg_temp.p(2);
update app.unions set deleted_at = now(), delete_op_id = :'op' where id = :'u';

set local role authenticated;
select pg_temp.bashkimi(1) as bashkimi_ne_kosh \gset
select pg_temp.lidhja(1, 3) as owner_lidhja \gset
select pg_temp.lidhja(2, 3) as viewer_lidhja \gset
reset role;

select is(:'partner_ne_kosh'::text, 'asgjë', 'Bashkimi me një partner në kosh nuk kthehet');
select is(:'bashkimi_ne_kosh'::text, 'asgjë', 'Bashkimi në kosh nuk kthehet, as për Owner-in');
select is(:'owner_lidhja'::text, 'GENETIC c1 f f', 'Owner-i e merr bashkimin në kosh, që ta ruajë grupimin');
select is(:'viewer_lidhja'::text, 'GENETIC pa f f', 'Viewer-i nuk e merr një bashkim që është në kosh');

-- Fëmija në kosh, me lidhjen ende aktive
update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p(4);
set local role authenticated;
select pg_temp.lidhja(1, 4) as femija_ne_kosh \gset
reset role;
select is(:'femija_ne_kosh'::text, 'asgjë', 'Lidhja me një person në kosh nuk kthehet');

-- 3. Kufizimi dhe trungu që fshihet
update app.persons set restricted_by_owner = true where id = pg_temp.p(3);
set local role authenticated;
select pg_temp.lidhja(2, 3) as i_kufizuar \gset
reset role;
select is(:'i_kufizuar'::text, 'asgjë', 'Kufizimi e fsheh menjëherë lidhjen me prindin');

update app.trees
set status = 'DELETING', deletion_requested_at = now(), deletion_due_at = now()
where id = :'a';
set local role authenticated;
select pg_temp.lidhja(1, 3) as duke_u_fshire \gset
reset role;
select is(:'duke_u_fshire'::text, 'asgjë', 'Trungu DELETING nuk kthen asgjë');

-- 4. Kolonat e tjera nuk lexohen as drejtpërdrejt
select is_empty(
  $$
    select t, k
    from unnest(array['app.unions', 'app.parent_child']) as t
    cross join unnest(array['created_by', 'updated_by', 'created_at', 'updated_at']) as k
    where has_column_privilege('authenticated', t, k, 'SELECT')
  $$,
  'authenticated nuk lexon autorët dhe kohët'
);

select * from finish();

rollback;
