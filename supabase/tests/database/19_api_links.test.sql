begin;

create extension if not exists pgtap with schema extensions;

select plan(52);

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

-- Trungu A, nga më i vjetri: Gjoni (1) dhe Dilja (2), Luani (3), Vera (4), Arta (5).
-- Marta (6) është bashkëshortja e dytë e Gjonit. Pali (9) është në trungun B.
create function pg_temp.p(p_nr integer)
returns uuid
language sql
strict
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p(nr), tree::uuid, emri, :'agim', :'agim'
from (values
  (1, :'a', 'Gjon'), (2, :'a', 'Dile'), (3, :'a', 'Luan'), (4, :'a', 'Vera'), (5, :'a', 'Arta'),
  (6, :'a', 'Marta'), (9, :'b', 'Pal')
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
create function pg_temp.lidh(
  p_parent integer, p_child integer, p_type text default 'GENETIC',
  p_certainty text default 'CONFIRMED', p_union uuid default null,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  perform api.link_parent(
    p_tree_id, pg_temp.p(p_parent), pg_temp.p(p_child), p_type, p_certainty, p_union
  );
  return 'ok';
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Lidhja aktive mes një prindi dhe një fëmije
create function pg_temp.l(p_parent integer, p_child integer)
returns app.parent_child
language sql
as $$
  select *
  from app.parent_child
  where parent_id = pg_temp.p(p_parent) and child_id = pg_temp.p(p_child)
    and deleted_at is null;
$$;

-- Ndryshon lidhjen aktive. Kthen versionin ose kodin e gabimit.
create function pg_temp.ndrysho(
  p_link_id uuid, p_version integer, p_type text, p_certainty text, p_union uuid default null,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  return api.update_link(p_tree_id, p_link_id, p_version, p_type, p_certainty, p_union);
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Fshin lidhjen. Kthen 'ok' ose kodin e gabimit.
create function pg_temp.fshi(
  p_link_id uuid, p_version integer,
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  perform api.delete_link(p_tree_id, p_link_id, p_version);
  return 'ok';
exception
  when raise_exception then return sqlerrm;
end;
$$;

-- Bashkimet: u1 është Gjoni me Dilen, u2 është Gjoni me Martën
\set u1 '00000000-0000-0000-0000-0000000000c1'
\set u2 '00000000-0000-0000-0000-0000000000c2'
insert into app.unions (id, tree_id, partner_a_id, partner_b_id, created_by, updated_by) values
  (:'u1', :'a', pg_temp.p(1), pg_temp.p(2), :'agim', :'agim'),
  (:'u2', :'a', pg_temp.p(1), pg_temp.p(6), :'agim', :'agim');

-- 1. Kush lidh
select pg_temp.hyr();
select is(pg_temp.lidh(1, 3), 'not_authenticated', 'Pa hyrje refuzohet');
select pg_temp.hyr(3);
select is(pg_temp.lidh(1, 3), 'not_owner', 'Viewer-i refuzohet');
select pg_temp.hyr(4);
select is(pg_temp.lidh(1, 3), 'tree_not_found', 'I huaji refuzohet');
select is(pg_temp.lidh(1, 9, p_tree_id => :'b'), 'person_not_found', 'Personi i trungut tjetër nuk gjendet');

-- 2. Krijimi
select pg_temp.hyr(1);
select is(pg_temp.lidh(1, 3, p_union => :'u1'), 'ok', 'Gjoni dhe Luani, përmes bashkimit');
select is(pg_temp.lidh(2, 3), 'ok', 'Dilja dhe Luani, pa bashkim');
select is(
  (select row(type, certainty, union_id, version, created_by)::text from pg_temp.l(1, 3)),
  format('(GENETIC,CONFIRMED,%s,1,%s)', :'u1', :'agim'),
  'Ruhen lloji, siguria, bashkimi dhe autori'
);
select is(pg_temp.lidh(1, 3, 'STEP'), 'link_exists', 'E njëjta lidhje refuzohet, edhe me lloj tjetër');
select is(pg_temp.lidh(3, 3), 'invalid_link_data', 'Askush nuk është prind i vetes');
select is(pg_temp.lidh(3, 4, 'BIOLOGICAL'), 'invalid_link_data', 'Lloji jashtë fjalorit refuzohet');
select is(pg_temp.lidh(3, 4, null), 'invalid_link_data', 'Lloji që mungon refuzohet');
select is(pg_temp.lidh(3, 4, 'GENETIC', null), 'invalid_link_data', 'Siguria që mungon refuzohet');
select is(pg_temp.lidh(3, 9), 'person_not_found', 'Fëmija nga trungu tjetër nuk gjendet');
select is(pg_temp.lidh(3, 4, p_union => :'u1'), 'link_union_mismatch', 'Prindi duhet të jetë partner');
select is(pg_temp.lidh(1, 4, p_union => pg_temp.p(1)), 'union_not_found', 'Bashkimi që nuk ekziston');

-- 3. Ciklet: Gjoni > Luani > Vera > Arta
select is(pg_temp.lidh(3, 1), 'link_cycle', 'Fëmija nuk bëhet prind i prindit');
select is(pg_temp.lidh(3, 4, 'STEP', 'POSSIBLE'), 'ok', 'Luani dhe Vera');
select is(pg_temp.lidh(4, 5, 'ADOPTIVE', 'CONTESTED'), 'ok', 'Vera dhe Arta');
select is(pg_temp.lidh(5, 1), 'link_cycle', 'Cikli zbulohet edhe përmes tri lidhjeve të çdo lloji');
select is(pg_temp.lidh(5, 1, 'STEP', 'POSSIBLE'), 'link_cycle', 'As një lidhje STEP nuk e mbyll ciklin');
select is(pg_temp.lidh(1, 5), 'ok', 'I njëjti paraardhës arrihet nga dy degë (FR-24)');

-- Pa kufi prindërish (K-14): Arta ka tashmë dy prindër
select is(pg_temp.lidh(2, 5), 'ok', 'Prindi i tretë');
select is(pg_temp.lidh(6, 5), 'ok', 'Prindi i katërt');

-- 4. Ndryshimi
select id as l from pg_temp.l(1, 3) \gset

select is(pg_temp.ndrysho(:'l', 1, 'ADOPTIVE', 'POSSIBLE', :'u2'), '2', 'Ndryshojnë të tria vlerat');
select is(
  (select row(type, certainty, union_id)::text from pg_temp.l(1, 3)),
  format('(ADOPTIVE,POSSIBLE,%s)', :'u2'), 'Vlerat e reja janë ruajtur'
);
select is(pg_temp.ndrysho(:'l', 2, 'ADOPTIVE', 'POSSIBLE', :'u2'), '2', 'Pa ndryshim versioni mbetet');
select is(pg_temp.ndrysho(:'l', 1, 'STEP', 'POSSIBLE'), 'version_conflict', 'Versioni i vjetër refuzohet');
select is(pg_temp.ndrysho(:'l', null, 'STEP', 'POSSIBLE'), 'version_conflict', 'Versioni që mungon refuzohet');
select is(pg_temp.ndrysho(:'l', 2, null, 'POSSIBLE'), 'invalid_link_data', 'Lloji nuk zbrazet');
select is(pg_temp.ndrysho(pg_temp.p(1), 1, 'STEP', 'POSSIBLE'), 'link_not_found', 'Lidhja që nuk ekziston');
select is(
  pg_temp.ndrysho((pg_temp.l(2, 3)).id, 1, 'GENETIC', 'CONFIRMED', :'u2'),
  'link_union_mismatch', 'Dilja nuk është partnere në bashkimin e dytë'
);

-- Kur fshihet partneri tjetër, bashkimi shkon në kosh, por lidhja mbetet
update app.unions set deleted_at = now(), delete_op_id = :'op' where id = :'u2';
select is(
  pg_temp.ndrysho(:'l', 2, 'STEP', 'POSSIBLE', :'u2'),
  '3', 'Lloji ndryshon edhe kur bashkimi i lidhjes është në kosh'
);
select is(pg_temp.lidh(6, 3, p_union => :'u2'), 'union_in_trash', 'Bashkimi në kosh nuk zgjidhet');

-- 5. Personi i kufizuar nga operatori, trungu në pritje dhe personi në kosh
update app.persons set restricted_by_operator = true where id = pg_temp.p(3);
select is(pg_temp.lidh(6, 3), 'person_restricted', 'Nuk lidhet');
select is(pg_temp.ndrysho(:'l', 3, 'GENETIC', 'CONFIRMED'), 'person_restricted', 'Nuk ndryshohet');
select is(pg_temp.fshi(:'l', 3), 'person_restricted', 'Nuk fshihet');
update app.persons set restricted_by_operator = false where id = pg_temp.p(3);

update app.trees
set status = 'PENDING_DELETION', deletion_requested_at = now(),
  deletion_due_at = now() + interval '30 days'
where id = :'a';
select is(pg_temp.lidh(6, 3), 'tree_read_only', 'Gjatë pritjes nuk lidhet');
select is(pg_temp.ndrysho(:'l', 3, 'GENETIC', 'CONFIRMED'), 'tree_read_only', 'Gjatë pritjes nuk ndryshohet');
select is(pg_temp.fshi(:'l', 3), 'tree_read_only', 'Gjatë pritjes nuk fshihet');
update app.trees
set status = 'ACTIVE', deletion_requested_at = null, deletion_due_at = null
where id = :'a';

-- 6. Fshirja
select pg_temp.hyr(3);
select is(pg_temp.ndrysho(:'l', 3, 'GENETIC', 'CONFIRMED'), 'not_owner', 'Viewer-i nuk ndryshon');
select is(pg_temp.fshi(:'l', 3), 'not_owner', 'Viewer-i nuk fshin');
select pg_temp.hyr(4);
select is(pg_temp.fshi(:'l', 3, :'b'), 'link_not_found', 'Lidhja nuk gjendet përmes një trungu tjetër');
select pg_temp.hyr(1);
select is(pg_temp.fshi(:'l', 2), 'version_conflict', 'Fshirja kërkon versionin e fundit');
select is(pg_temp.fshi(:'l', 3), 'ok', 'Owner-i e fshin lidhjen');
select is(
  (
    select row(o.actor_user_id, o.tree_id, l.updated_by)::text
    from app.parent_child as l
    join app.delete_operations as o on o.id = l.delete_op_id
    where l.id = :'l' and l.deleted_at is not null
  ),
  format('(%s,%s,%s)', :'agim', :'a', :'agim'), 'Lidhja është në kosh, me operacionin e vet'
);
select is(pg_temp.fshi(:'l', 4), 'link_in_trash', 'Lidhja në kosh nuk fshihet përsëri');
select is(pg_temp.ndrysho(:'l', 4, 'GENETIC', 'CONFIRMED'), 'link_in_trash', 'As nuk ndryshohet');
select is(pg_temp.lidh(1, 3), 'ok', 'Të njëjtët persona lidhen përsëri');

-- Lidhjet në kosh nuk llogariten te cikli: pa Verën, Arta nuk varet më nga Luani
select is(pg_temp.fshi((pg_temp.l(4, 5)).id, 1), 'ok', 'Vera dhe Arta ndahen');
select is(pg_temp.lidh(5, 3), 'ok', 'Arta bëhet prind i Luanit, sepse lidhja e vjetër është në kosh');
-- Edhe më lart në degë. Po të numërohej lidhja në kosh, këtu do të dilte link_cycle.
select is(pg_temp.lidh(3, 4), 'link_exists', 'Zinxhiri Vera > Arta > Luani është i ndërprerë');

update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p(6);
select is(pg_temp.lidh(6, 4), 'person_in_trash', 'Personi në kosh nuk lidhet');

select * from finish();

rollback;