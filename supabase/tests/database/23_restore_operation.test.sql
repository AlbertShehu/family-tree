begin;

create extension if not exists pgtap with schema extensions;

select plan(32);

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

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000003', 'VIEWER'),
  (:'b', '00000000-0000-0000-0000-000000000004', 'OWNER');

-- Gjoni (1) dhe Dilja (2) janë çift me fëmijën Luan (3), dhe Vera (4) është e bija e Luanit.
create function pg_temp.p(p_nr integer)
returns uuid
language sql
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p(nr), :'a', 'Emri', :'agim', :'agim'
from generate_series(1, 4) as nr;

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

select pg_temp.hyr(1);

-- Emrat e shkurtër: 'u12' është bashkimi i 1 me 2, 'l13' lidhja nga prindi 1 te fëmija 3
create temp table emrat (emri text primary key, id uuid);

insert into emrat select 'p' || nr, pg_temp.p(nr) from generate_series(1, 4) as nr;
insert into emrat values ('u12', api.create_union(:'a', pg_temp.p(1), pg_temp.p(2), 'MARRIAGE'));

create function pg_temp.lidh(p_emri text, p_union text default null)
returns void
language sql
as $$
  insert into emrat
  select p_emri, api.link_parent(
    '00000000-0000-0000-0000-0000000000aa',
    pg_temp.p(substr(p_emri, 2, 1)::int), pg_temp.p(substr(p_emri, 3, 1)::int),
    'GENETIC', 'CONFIRMED', (select id from emrat where emri = p_union)
  );
$$;

select pg_temp.lidh('l13', 'u12');
select pg_temp.lidh('l23', 'u12');
select pg_temp.lidh('l34');

create temp table operacionet (emri text primary key, id uuid);

-- Fshin një person me versionin dhe numrin e tij të tanishëm
create function pg_temp.fshi(p_nr integer, p_op text)
returns void
language sql
as $$
  insert into operacionet
  select p_op, api.delete_person(
    p.tree_id, p.id, p.version,
    (
      select count(*)::int from app.parent_child
      where p.id in (parent_id, child_id) and deleted_at is null
    ) + (
      select count(*)::int from app.unions
      where p.id in (partner_a_id, partner_b_id) and deleted_at is null
    )
  )
  from app.persons as p
  where p.id = pg_temp.p(p_nr);
$$;

-- Rikthen. Kthen rezultatin e çdo elementi, ose kodin e gabimit.
create function pg_temp.rikthe(
  p_op text, p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  return (
    select string_agg(e.emri || ' ' || r.result, ', ' order by e.emri)
    from api.restore_operation(p_tree_id, (select id from operacionet where emri = p_op)) as r
    join emrat as e on e.id = r.item_id
  );
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Çfarë është aktive tani
create function pg_temp.aktive()
returns text
language sql
as $$
  select string_agg(e.emri, ' ' order by e.emri)
  from emrat as e
  where e.id in (
    select id from app.persons where deleted_at is null
    union all
    select id from app.unions where deleted_at is null
    union all
    select id from app.parent_child where deleted_at is null
  );
$$;

-- 1. Kush rikthen
select pg_temp.fshi(1, 'gjoni');
select is(pg_temp.aktive(), 'l23 l34 p2 p3 p4', 'Gjoni shkoi në kosh me bashkimin dhe lidhjen');

select pg_temp.hyr();
select is(pg_temp.rikthe('gjoni'), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.rikthe('gjoni'), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.rikthe('gjoni'), 'tree_not_found', 'I huaji refuzohet');
select is(pg_temp.rikthe('gjoni', :'b'), 'operation_not_found', 'As përmes trungut të vet');
select pg_temp.hyr(1);
select is(pg_temp.rikthe('nuk ekziston'), 'operation_not_found', 'Operacioni që nuk ekziston');

update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.rikthe('gjoni'), 'tree_read_only', 'Gjatë pritjes nuk rikthehet (FR-84)');
update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = :'a';

update app.persons set restricted_by_operator = true where id = pg_temp.p(1);
select is(pg_temp.rikthe('gjoni'), 'person_restricted', 'Personi i kufizuar nga operatori nuk rikthehet');
update app.persons set restricted_by_operator = false where id = pg_temp.p(1);

-- 2. Rasti i thjeshtë: gjithçka kthehet me të njëjtin operacion
select is(
  pg_temp.rikthe('gjoni'), 'l13 RESTORED, p1 RESTORED, u12 RESTORED',
  'Personi, bashkimi dhe lidhja kthehen bashkë'
);
select is(
  (select row(l.union_id, l.delete_op_id, l.updated_by)::text from app.parent_child as l join emrat as e using (id) where e.emri = 'l13'),
  (select format('(%s,,%s)', id, :'agim') from emrat where emri = 'u12'),
  'Lidhja e ka përsëri grupimin'
);
select is(pg_temp.rikthe('gjoni'), 'operation_restored', 'I njëjti operacion nuk rikthehet dy herë');
select is(
  (
    select count(*)::int from audit.log
    where op_id = (select id from operacionet where emri = 'gjoni')
      and operation = 'UPDATE' and new ->> 'deleted_at' is null
  ),
  3, 'Audit-i e ka rikthimin me të njëjtin operacion'
);

-- 3. Dy partnerët në operacione të ndryshme. Bashkimi pret njësoj si lidhja.
select pg_temp.fshi(1, 'gjoni 2');
select pg_temp.fshi(2, 'dilja 2');
select is(
  pg_temp.rikthe('gjoni 2'), 'l13 RESTORED, p1 RESTORED, u12 WAITING',
  'Bashkimi pret Dilen, kurse lidhja me Luanin kthehet'
);
select is(pg_temp.aktive(), 'l13 l34 p1 p3 p4', 'Bashkimi është ende në kosh');
select is(
  pg_temp.rikthe('dilja 2'), 'l23 RESTORED, p2 RESTORED, u12 RESTORED',
  'Kur kthehet Dilja, bashkimi kthehet vetë'
);
select is(
  (select count(*)::int from app.parent_child where union_id = (select id from emrat where emri = 'u12') and deleted_at is null),
  2, 'Të dyja lidhjet e kanë përsëri grupimin'
);

-- Radha e kundërt: kthehet së pari ai që u fshi i dyti
select pg_temp.fshi(1, 'gjoni 3');
select pg_temp.fshi(2, 'dilja 3');
select is(
  pg_temp.rikthe('dilja 3'), 'l23 RESTORED, p2 RESTORED',
  'Bashkimi nuk preket, sepse është te operacioni i Gjonit'
);
select is(
  pg_temp.rikthe('gjoni 3'), 'l13 RESTORED, p1 RESTORED, u12 RESTORED',
  'Me Gjonin kthehet edhe bashkimi'
);

-- 4. Lidhja mes dy personave në kosh
select pg_temp.fshi(3, 'luani 4');
select pg_temp.fshi(4, 'vera 4');
select is(
  pg_temp.rikthe('luani 4'), 'l13 RESTORED, l23 RESTORED, l34 WAITING, p3 RESTORED',
  'Lidhja me Verën pret'
);
select is(pg_temp.rikthe('luani 4'), 'l34 WAITING', 'Prova e përsëritur ende pret');
select is(pg_temp.rikthe('vera 4'), 'l34 RESTORED, p4 RESTORED', 'Me Verën kthehet edhe lidhja');

-- 5. Lidhja e fshirë veçmas nuk kthehet pa u kërkuar
insert into operacionet
select 'l34 5', api.delete_link(l.tree_id, l.id, l.version)
from app.parent_child as l join emrat as e using (id) where e.emri = 'l34';
select pg_temp.fshi(4, 'vera 5');
select is(pg_temp.rikthe('vera 5'), 'p4 RESTORED', 'Vera kthehet pa lidhjen e fshirë veçmas');
select is(pg_temp.rikthe('l34 5'), 'l34 RESTORED', 'Lidhja kthehet me operacionin e vet');

-- 6. Konfliktet. Vera fshihet, dhe ndërkohë ndryshon trungu.
select pg_temp.fshi(4, 'vera 6');
update app.delete_operations
set created_at = now() - interval '1920 hours'
where id = (select id from operacionet where emri = 'vera 6');
update app.persons set restricted_by_operator = true where id = pg_temp.p(3);
select is(
  pg_temp.rikthe('vera 6'), 'l34 RESTRICTED, p4 RESTORED',
  'Kufizimi i Luanit e ndalon lidhjen, jo personin'
);
update app.persons set restricted_by_operator = false where id = pg_temp.p(3);

select pg_temp.lidh('l43');
select is(pg_temp.rikthe('vera 6'), 'l34 CYCLE', 'Lidhja e kundërt do të mbyllte një cikël');
insert into operacionet
select 'l43 6', api.delete_link(l.tree_id, l.id, l.version)
from app.parent_child as l join emrat as e using (id) where e.emri = 'l43';

update emrat set emri = 'l34 e vjetër' where emri = 'l34';
select pg_temp.lidh('l34');
select is(pg_temp.rikthe('vera 6'), 'l34 e vjetër DUPLICATE', 'Lidhja e njëjtë ekziston tashmë');
insert into operacionet
select 'l34 6', api.delete_link(l.tree_id, l.id, l.version)
from app.parent_child as l join emrat as e using (id) where e.emri = 'l34';
select is(pg_temp.rikthe('vera 6'), 'l34 e vjetër RESTORED', 'Pasi zgjidhet konflikti, prova ia del');

-- 7. Bashkimi i fshirë veçmas, me një lidhje që ishte në kosh
select pg_temp.fshi(3, 'luani 7');
insert into operacionet
select 'u12 7', api.delete_union(u.tree_id, u.id, u.version, 0)
from app.unions as u join emrat as e using (id) where e.emri = 'u12';
select is(
  pg_temp.rikthe('luani 7'), 'l13 RESTORED, l23 RESTORED, l34 e vjetër RESTORED, p3 RESTORED',
  'Luani kthehet me lidhjet e tij'
);
select is(
  (select count(union_id)::int from app.parent_child where child_id = pg_temp.p(3) and deleted_at is null),
  0, 'Grupimi nuk kthehet, sepse bashkimi u fshi me delete_union'
);
insert into emrat values ('u12 i ri', api.create_union(:'a', pg_temp.p(1), pg_temp.p(2), 'UNKNOWN'));
select is(pg_temp.rikthe('u12 7'), 'u12 DUPLICATE', 'Çifti ka tashmë një bashkim të ri');

-- 8. Afati prej 90 ditësh. Vera u fshi 80 ditë (1920 orë) më parë dhe u provua katër herë.
select is(
  (
    select created_at from app.delete_operations
    where id = (select id from operacionet where emri = 'vera 6')
  ),
  now() - interval '1920 hours', 'Provat nuk e ndryshojnë kohën e fshirjes'
);
update app.delete_operations
set purged_at = now()
where id = (select id from operacionet where emri = 'u12 7');
select is(pg_temp.rikthe('u12 7'), 'operation_not_found', 'Operacioni i pastruar nuk rikthehet');

select * from finish();

rollback;
