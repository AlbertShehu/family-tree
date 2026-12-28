begin;

create extension if not exists pgtap with schema extensions;

select plan(21);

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
select pg_temp.p(nr), :'a', emri, :'agim', :'agim'
from (values (1, 'Gjon'), (2, 'Dile'), (3, 'Luan'), (4, 'Vera')) as v (nr, emri);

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

-- Përmbledhja ose rikthimi. Kthen rezultatin e çdo elementi, ose kodin e gabimit.
create function pg_temp.provo(p_funksioni text, p_op text)
returns text
language plpgsql
as $$
declare
  result text;
begin
  execute format(
    'select string_agg(e.emri || '' '' || r.result, '', '' order by e.emri)
     from api.%I($1, $2) as r join emrat as e on e.id = r.item_id', p_funksioni
  )
  into result
  using '00000000-0000-0000-0000-0000000000aa'::uuid, (select id from operacionet where emri = p_op);
  return result;
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Koshi si e sheh përdoruesi i kyçur, me të drejtat e authenticated:
-- operacioni, elementi, emrat dhe nëse pret
grant select on emrat, operacionet to authenticated;
create function pg_temp.koshi()
returns text
language sql
as $$
  select coalesce(
    string_agg(
      concat_ws(
        ' ', o.emri || ':', e.emri, t.first_name, t.other_first_name,
        case when t.is_waiting then 'PRET' end
      ),
      ', ' order by o.emri, e.emri
    ),
    'bosh'
  )
  from api.trash('00000000-0000-0000-0000-0000000000aa') as t
  join emrat as e on e.id = t.item_id
  join operacionet as o on o.id = t.operation_id;
$$;
grant execute on function pg_temp.koshi(), pg_temp.hyr(integer) to authenticated;

-- 1. Lista. Bashkimi shkon te operacioni i Gjonit, që u fshi i pari.
select pg_temp.fshi(1, 'gjoni');
select pg_temp.fshi(2, 'dilja');

set local role authenticated;
select pg_temp.koshi() as owner \gset
reset role;
select is(
  :'owner'::text,
  'dilja: l23 Dile Luan, dilja: p2 Dile, gjoni: l13 Gjon Luan, gjoni: p1 Gjon, gjoni: u12 Gjon Dile',
  'Owner-i sheh çdo element te operacioni i vet, me emrat'
);

select results_eq(
  $$
    select distinct t.deleted_by_name, t.deleted_at = o.created_at, t.expires_at = o.created_at + interval '90 days'
    from api.trash('00000000-0000-0000-0000-0000000000aa') as t
    join app.delete_operations as o on o.id = t.operation_id
  $$,
  $$ values ('Agim', true, true) $$,
  'Kush e fshiu, kur, dhe deri kur ruhet'
);

set local role authenticated;
select pg_temp.hyr(3);
select pg_temp.koshi() as viewer \gset
select pg_temp.hyr(4);
select pg_temp.koshi() as i_huaj \gset
select pg_temp.hyr();
select pg_temp.koshi() as pa_hyrje \gset
reset role;
select is(:'viewer'::text, 'bosh', 'Viewer-i nuk sheh asgjë nga koshi');
select is(:'i_huaj'::text, 'bosh', 'Owner-i i një trungu tjetër nuk sheh asgjë');
select is(:'pa_hyrje'::text, 'bosh', 'Pa hyrje nuk duket asgjë');

-- 2. Përmbledhja: kush e sheh
select is(pg_temp.provo('restore_preview', 'gjoni'), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.provo('restore_preview', 'gjoni'), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.provo('restore_preview', 'gjoni'), 'tree_not_found', 'I huaji refuzohet');
select pg_temp.hyr(1);
select is(pg_temp.provo('restore_preview', 'nuk ekziston'), 'operation_not_found', 'Operacioni që nuk ekziston');

-- 3. Përmbledhja nuk ndryshon asgjë, dhe rikthimi jep të njëjtin rezultat
create function pg_temp.gjendja()
returns text
language sql
as $$
  select md5(concat(
    (select jsonb_agg(p order by p.id) from app.persons as p),
    (select jsonb_agg(u order by u.id) from app.unions as u),
    (select jsonb_agg(l order by l.id) from app.parent_child as l),
    (select jsonb_agg(o order by o.id) from app.delete_operations as o),
    (select count(*) from audit.log)
  ));
$$;

select pg_temp.gjendja() as para \gset
select is(
  pg_temp.provo('restore_preview', 'gjoni'), 'l13 RESTORED, p1 RESTORED, u12 WAITING',
  'Përmbledhja tregon çfarë kthehet dhe çfarë pret'
);
select is(pg_temp.gjendja(), :'para'::text, 'Asnjë rresht nuk ka ndryshuar, as audit-i');
select is(
  pg_temp.provo('restore_operation', 'gjoni'), 'l13 RESTORED, p1 RESTORED, u12 WAITING',
  'Rikthimi jep të njëjtin rezultat'
);
select is(
  pg_temp.koshi(), 'dilja: l23 Dile Luan, dilja: p2 Dile, gjoni: u12 Gjon Dile PRET',
  'Te koshi duket që bashkimi pret'
);
select is(
  pg_temp.provo('restore_preview', 'dilja'), 'l23 RESTORED, p2 RESTORED, u12 RESTORED',
  'Përmbledhja e Diles tregon edhe bashkimin që e pret'
);
select is(
  pg_temp.provo('restore_operation', 'dilja'), 'l23 RESTORED, p2 RESTORED, u12 RESTORED',
  'Edhe rikthimi'
);
select is(pg_temp.koshi(), 'bosh', 'Koshi është bosh');
select is(pg_temp.provo('restore_preview', 'dilja'), 'operation_restored', 'Nuk ka mbetur asgjë për t’u rikthyer');

-- 4. Konflikti duket para rikthimit
select pg_temp.fshi(4, 'vera');
update app.persons set restricted_by_operator = true where id = pg_temp.p(3);
select is(
  pg_temp.provo('restore_preview', 'vera'), 'l34 RESTRICTED, p4 RESTORED',
  'Përmbledhja tregon arsyen'
);
update app.persons set restricted_by_operator = true where id = pg_temp.p(4);
select is(pg_temp.provo('restore_preview', 'vera'), 'person_restricted', 'Personi i kufizuar nuk rikthehet');

update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.provo('restore_preview', 'vera'), 'tree_read_only', 'Gjatë pritjes nuk ka rikthim');
select is(pg_temp.koshi(), 'vera: l34 Luan Vera, vera: p4 Vera', 'Por koshi shihet ende');

select * from finish();

rollback;