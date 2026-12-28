begin;

create extension if not exists pgtap with schema extensions;

select plan(34);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi: Owner te trungu A
--   Besa: Viewer te trungu A
--   Cena: Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('00000000-0000-0000-0000-000000000002', 'b@example.test'),
  ('00000000-0000-0000-0000-000000000003', 'c@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('00000000-0000-0000-0000-000000000002', 'Besa', 'sq', now()),
  ('00000000-0000-0000-0000-000000000003', 'Cena', 'de', now());

\set agim '00000000-0000-0000-0000-000000000001'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'
\set op '00000000-0000-0000-0000-00000000d0aa'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000002', 'VIEWER'),
  (:'b', '00000000-0000-0000-0000-000000000003', 'OWNER');

insert into app.delete_operations (id, tree_id, actor_user_id) values (:'op', :'a', :'agim');

-- Trungu A: Gjoni (1), Dilja (2), Marta (3), Luani (4), Vera (5). Trungu B: Pali (9).
create function pg_temp.p(p_nr integer)
returns uuid
language sql
as $$ select format('00000000-0000-0000-0000-0000000000f%s', p_nr)::uuid $$;

insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p(nr), tree::uuid, emri, :'agim', :'agim'
from (values
  (1, :'a', 'Gjon'), (2, :'a', 'Dile'), (3, :'a', 'Marta'), (4, :'a', 'Luan'), (5, :'a', 'Vera'),
  (9, :'b', 'Pal')
) as v (nr, tree, emri);

-- Të dy funksionet kthejnë 'ok' ose kodin e gabimit
create function pg_temp.bashko(
  p_1 integer, p_2 integer, p_type text default 'MARRIAGE',
  p_id uuid default gen_random_uuid()
)
returns text
language plpgsql
as $$
begin
  insert into app.unions (id, tree_id, partner_a_id, partner_b_id, type, created_by, updated_by)
  values (
    p_id, '00000000-0000-0000-0000-0000000000aa',
    least(pg_temp.p(p_1), pg_temp.p(p_2)), greatest(pg_temp.p(p_1), pg_temp.p(p_2)), p_type,
    '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'
  );
  return 'ok';
exception
  when others then return sqlstate;
end;
$$;

create function pg_temp.lidh(
  p_parent integer, p_child integer, p_type text default 'GENETIC',
  p_certainty text default 'CONFIRMED', p_union uuid default null
)
returns text
language plpgsql
as $$
begin
  insert into app.parent_child (
    tree_id, parent_id, child_id, type, certainty, union_id, created_by, updated_by
  )
  values (
    '00000000-0000-0000-0000-0000000000aa', pg_temp.p(p_parent), pg_temp.p(p_child),
    p_type, p_certainty, p_union,
    '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'
  );
  return 'ok';
exception
  when others then return sqlstate;
end;
$$;

-- 1. Të drejtat
select is_empty(
  $$
    select t, r
    from unnest(array['app.unions', 'app.parent_child']) as t
    cross join unnest(array['anon', 'authenticated', 'service_role']) as r
    where has_any_column_privilege(r::name, t, 'SELECT, INSERT, UPDATE')
  $$,
  'Asnjë rol i API-së nuk ka ende të drejta mbi bashkimet dhe lidhjet'
);

-- 2. Bashkimet. Rimartesa: Gjoni me Dilen, pastaj me Martën.
\set u1 '00000000-0000-0000-0000-0000000000c1'
\set u2 '00000000-0000-0000-0000-0000000000c2'

select is(pg_temp.bashko(1, 2, 'MARRIAGE', :'u1'), 'ok', 'Bashkimi i parë');
select is(pg_temp.bashko(1, 3, 'PARTNERSHIP', :'u2'), 'ok', 'I njëjti person ka një bashkim të dytë');
select is(pg_temp.bashko(2, 1), '23505', 'I njëjti çift nuk bashkohet dy herë');
select is(pg_temp.bashko(1, 1), '23514', 'Askush nuk është partner me veten');
select is(pg_temp.bashko(1, 9), '23503', 'Partneri i një trungu tjetër refuzohet');
select is(pg_temp.bashko(4, 5, 'WEDDING'), '23514', 'Lloji jashtë fjalorit refuzohet');
select throws_ok(
  format('update app.unions set partner_b_id = pg_temp.p(5) where id = %L', :'u1'),
  '23514', null, 'Partnerët nuk ndryshohen'
);

update app.unions set type = 'UNKNOWN' where id = :'u1';
select is(
  (select row(type, version)::text from app.unions where id = :'u1'),
  '(UNKNOWN,2)', 'Lloji ndryshon, dhe versioni rritet'
);

-- 3. Lidhjet. Luani është i Diles, Vera e Martës, të dy nga Gjoni.
select is(pg_temp.lidh(1, 4, p_union => :'u1'), 'ok', 'Gjoni dhe Luani, përmes bashkimit të parë');
select is(pg_temp.lidh(2, 4, p_union => :'u1'), 'ok', 'Dilja dhe Luani, përmes të njëjtit bashkim');
select is(pg_temp.lidh(1, 5, p_union => :'u2'), 'ok', 'Gjoni dhe Vera, përmes bashkimit të dytë');
select is(pg_temp.lidh(3, 5), 'ok', 'Marta dhe Vera, pa bashkim');
select is(pg_temp.lidh(3, 4, 'STEP', 'CONFIRMED', :'u2'), 'ok', 'Marta është njerka e Luanit');

select is(pg_temp.lidh(1, 4, 'ADOPTIVE'), '23505', 'I njëjti prind nuk lidhet dy herë, as me lloj tjetër');
select is(pg_temp.lidh(4, 4), '23514', 'Askush nuk është prind i vetes');
select is(pg_temp.lidh(9, 4), '23503', 'Prindi i një trungu tjetër refuzohet');
select is(pg_temp.lidh(4, 9), '23503', 'Fëmija i një trungu tjetër refuzohet');
select is(pg_temp.lidh(2, 5, 'BIOLOGICAL'), '23514', 'Lloji jashtë fjalorit refuzohet');
select is(pg_temp.lidh(2, 5, null), '23502', 'Lloji që mungon refuzohet');
select is(pg_temp.lidh(2, 5, 'STEP', null), '23502', 'Siguria që mungon refuzohet');
select is(pg_temp.lidh(2, 5, 'STEP', 'CONFIRMED', :'u2'), '23514', 'Prindi që nuk është partner refuzohet');

select throws_ok(
  format(
    'update app.parent_child set union_id = %L where parent_id = pg_temp.p(2)', :'u2'
  ),
  '23514', null, 'Prindi duhet të jetë partner edhe kur ndryshon bashkimi'
);
select throws_ok(
  $$ update app.parent_child set child_id = pg_temp.p(5) where parent_id = pg_temp.p(2) $$,
  '23514', null, 'Fëmija nuk ndryshohet'
);

update app.parent_child
set type = 'ADOPTIVE', union_id = null
where parent_id = pg_temp.p(3) and child_id = pg_temp.p(4);
select is(
  (
    select row(type, union_id, version)::text
    from app.parent_child
    where parent_id = pg_temp.p(3) and child_id = pg_temp.p(4)
  ),
  '(ADOPTIVE,,2)', 'Njerka që birëson: ndryshojnë lloji dhe bashkimi, dhe versioni rritet'
);

select throws_ok(
  format('delete from app.persons where id = %L', pg_temp.p(4)),
  '23503', null, 'Personi me lidhje nuk fshihet drejtpërdrejt'
);

-- 4. Koshi: çifti dhe lidhja në kosh nuk e pengojnë një krijim të ri
select throws_ok(
  format('update app.unions set deleted_at = now() where id = %L', :'u1'),
  '23514', null, 'Fshirja pa operacion refuzohet'
);

update app.unions set deleted_at = now(), delete_op_id = :'op' where id = :'u1';
update app.parent_child set deleted_at = now(), delete_op_id = :'op' where parent_id = pg_temp.p(2);

select is(pg_temp.bashko(1, 2), 'ok', 'Çifti në kosh lejon një bashkim të ri');
select is(pg_temp.lidh(2, 4), 'ok', 'Lidhja në kosh lejon një lidhje të re');

select is(
  (
    select count(*)::int
    from audit.log
    where op_id = :'op' and table_name in ('unions', 'parent_child')
  ),
  2, 'Audit-i i mban të dyja fshirjet me të njëjtin operacion'
);

-- 5. RLS. Grant-i vlen vetëm për këtë test dhe zhduket me rollback.
grant select on app.unions, app.parent_child to authenticated;

set local role authenticated;

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000001"}';
select (select count(*) from app.unions) || '|' || (select count(*) from app.parent_child) as owner \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000002"}';
select (select count(*) from app.unions) || '|' || (select count(*) from app.parent_child) as viewer \gset

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-000000000003"}';
select (select count(*) from app.unions) || '|' || (select count(*) from app.parent_child) as i_huaj \gset

select throws_ok(
  $$ delete from app.parent_child $$,
  '42501', null, 'DELETE direkt refuzohet'
);

reset role;

select is(:'owner'::text, '3|6', 'Owner-i sheh edhe ato që janë në kosh');
select is(:'viewer'::text, '2|5', 'Viewer-i nuk sheh koshin');
select is(:'i_huaj'::text, '0|0', 'Owner-i i një trungu tjetër nuk sheh asgjë');

select * from finish();

rollback;
