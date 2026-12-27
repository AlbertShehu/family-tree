begin;

create extension if not exists pgtap with schema extensions;

select plan(41);

-- Të dhëna sintetike, që zhduken me rollback: dy trungje të Agimit
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now());

insert into app.trees (id, name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000aa', 'Trungu A',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000bb', 'Trungu B',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

insert into app.delete_operations (id, tree_id, actor_user_id) values
  ('00000000-0000-0000-0000-00000000d0aa', '00000000-0000-0000-0000-0000000000aa',
   '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-00000000d0bb', '00000000-0000-0000-0000-0000000000bb',
   '00000000-0000-0000-0000-000000000001');

insert into app.persons (id, tree_id, first_name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000aa', 'Gjon',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

-- Provon një ndryshim te Gjoni. Kthen kodin e gabimit ose 'ok', pa e ruajtur ndryshimin.
create function pg_temp.provo(p_set text)
returns text
language plpgsql
as $$
begin
  execute 'update app.persons set ' || p_set
    || ' where id = ''00000000-0000-0000-0000-0000000000f1''';
  raise exception using errcode = 'ZZ000';
exception
  when sqlstate 'ZZ000' then return 'ok';
  when others then return sqlstate;
end;
$$;

-- 1. Të drejtat: authenticated lexon vetëm personat, për app.visible_person()
select is_empty(
  $$
    select t, r
    from unnest(array['app.persons', 'app.delete_operations']) as t
    cross join unnest(array['anon', 'authenticated', 'service_role']) as r
    where has_any_column_privilege(r::name, t, 'SELECT, INSERT, UPDATE')
      and not (r = 'authenticated' and t = 'app.persons')
  $$,
  'Rolet e tjera të API-së nuk kanë të drejta mbi personat, dhe askush mbi operacionet'
);

-- 2. Parazgjedhjet dhe vlerat e fjalorit
select results_eq(
  $$ select gender, life_status, version from app.persons where id = '00000000-0000-0000-0000-0000000000f1' $$,
  $$ values ('UNKNOWN', 'UNKNOWN', 1) $$,
  'Personi i ri ka gjini dhe status të panjohur, me version 1'
);

select is(pg_temp.provo($$gender = 'MALE'$$), 'ok', 'MALE lejohet');
select is(pg_temp.provo($$gender = 'FEMALE'$$), 'ok', 'FEMALE lejohet');
select is(pg_temp.provo($$gender = 'OTHER'$$), 'ok', 'OTHER lejohet');
select is(pg_temp.provo($$gender = 'male'$$), '23514', 'Gjinia jashtë fjalorit refuzohet');
select is(pg_temp.provo($$life_status = 'ALIVE'$$), 'ok', 'ALIVE lejohet');
select is(pg_temp.provo($$life_status = 'DECEASED'$$), 'ok', 'DECEASED lejohet pa datë vdekjeje');
select is(pg_temp.provo($$life_status = 'DEAD'$$), '23514', 'Statusi jashtë fjalorit refuzohet');

-- 3. Emrat dhe tekstet
select is(pg_temp.provo($$first_name = null, last_name = 'Kola'$$), 'ok', 'Mjafton mbiemri');
select is(
  pg_temp.provo($$first_name = null, llagap = 'Kola'$$), '23514',
  'Pa emër dhe pa mbiemër refuzohet, edhe me llagap'
);
select is(pg_temp.provo($$first_name = ''$$), '23514', 'Emri bosh refuzohet');
select is(pg_temp.provo($$first_name = ' Gjon'$$), '23514', 'Hapësira në fillim refuzohet');
select is(pg_temp.provo($$first_name = repeat('a', 100)$$), 'ok', 'Emri me 100 karaktere lejohet');
select is(pg_temp.provo($$first_name = repeat('a', 101)$$), '23514', 'Emri me 101 refuzohet');
select is(pg_temp.provo($$birth_place = repeat('a', 201)$$), '23514', 'Vendi me 201 refuzohet');
select is(pg_temp.provo($$biography = repeat('a', 10000)$$), 'ok', 'Biografia me 10000 lejohet');
select is(pg_temp.provo($$biography = repeat('a', 10001)$$), '23514', 'Biografia me 10001 refuzohet');

-- 4. Datat e pjesshme
select is(pg_temp.provo('birth_year = 1880'), 'ok', 'Vetëm viti lejohet');
select is(
  pg_temp.provo('birth_year = 1880, birth_approximate = true'), 'ok',
  'Rreth vitit 1880 lejohet'
);
select is(pg_temp.provo('birth_year = 1880, birth_month = 5'), 'ok', 'Viti dhe muaji lejohen');
select is(
  pg_temp.provo('birth_year = 1880, birth_month = 5, birth_approximate = true'), '23514',
  'E përafërt me muaj refuzohet'
);
select is(pg_temp.provo('birth_approximate = true'), '23514', 'E përafërt pa vit refuzohet');
select is(pg_temp.provo('birth_month = 5'), '23514', 'Muaji pa vit refuzohet');
select is(pg_temp.provo('birth_year = 1880, birth_day = 5'), '23514', 'Dita pa muaj refuzohet');
select is(pg_temp.provo('birth_year = 1880, birth_month = 13'), '23514', 'Muaji 13 refuzohet');
select is(
  pg_temp.provo('birth_year = 2024, birth_month = 2, birth_day = 29'), 'ok',
  '29 shkurti lejohet në vit të brishtë'
);
select is(
  pg_temp.provo('birth_year = 1900, birth_month = 2, birth_day = 29'), '23514',
  '29 shkurti refuzohet në një vit që nuk është i brishtë'
);
select is(
  pg_temp.provo('birth_year = 1999, birth_month = 12, birth_day = 31'), 'ok',
  '31 dhjetori lejohet'
);
select is(pg_temp.provo('death_year = 1950'), '23514', 'Data e vdekjes pa DECEASED refuzohet');
select is(
  pg_temp.provo($$death_year = 1950, life_status = 'DECEASED'$$), 'ok',
  'Data e vdekjes me DECEASED lejohet'
);
select is(
  pg_temp.provo($$birth_year = 1960, death_year = 1950, life_status = 'DECEASED'$$), 'ok',
  'Vdekja para lindjes nuk bllokohet nga databaza'
);

-- 5. Koshi dhe ndarja e trungjeve
select is(pg_temp.provo('deleted_at = now()'), '23514', 'Fshirja pa operacion refuzohet');
select is(
  pg_temp.provo($$delete_op_id = '00000000-0000-0000-0000-00000000d0aa'$$), '23514',
  'Operacioni pa kohën e fshirjes refuzohet'
);
select is(
  pg_temp.provo(
    $$deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0bb'$$
  ),
  '23503', 'Operacioni i një trungu tjetër refuzohet'
);

-- 6. Versioni
update app.persons set version = 50, last_name = 'Kola' where id = '00000000-0000-0000-0000-0000000000f1';

select is(
  (select version from app.persons where id = '00000000-0000-0000-0000-0000000000f1'), 2,
  'Versioni rritet me një, edhe kur dikush e vendos vetë'
);

-- 7. Audit-i: fshirja dhe rikthimi mbajnë të njëjtin operacion
select set_config(
  'request.jwt.claims', '{"sub": "00000000-0000-0000-0000-000000000001"}', true
);

update app.persons
set deleted_at = now(), delete_op_id = '00000000-0000-0000-0000-00000000d0aa'
where id = '00000000-0000-0000-0000-0000000000f1';

update app.persons set deleted_at = null, delete_op_id = null where id = '00000000-0000-0000-0000-0000000000f1';

select results_eq(
  $$
    select operation, actor_type, op_id
    from audit.log
    where table_name = 'persons' and row_id = '00000000-0000-0000-0000-0000000000f1'
    order by at
  $$,
  $$
    values
      ('INSERT', 'SYSTEM', null::uuid),
      ('UPDATE', 'SYSTEM', null),
      ('UPDATE', 'USER', '00000000-0000-0000-0000-00000000d0aa'),
      ('UPDATE', 'USER', '00000000-0000-0000-0000-00000000d0aa')
  $$,
  'Audit-i ka aktorin dhe operacionin e saktë'
);

select is(
  (
    select array_agg((new ->> 'version')::int order by at)
    from audit.log
    where table_name = 'persons' and row_id = '00000000-0000-0000-0000-0000000000f1'
  ),
  array[1, 2, 3, 4],
  'Audit-i ruan versionin e çdo ndryshimi'
);

select is(
  (select count(*)::int from audit.log where table_name = 'delete_operations' and row_id::text like '00000000-0000-0000-0000-00000000d0%'),
  2,
  'Operacionet e fshirjes regjistrohen në audit'
);

-- 8. Çelësat dhe pronësia
select throws_ok(
  $$ delete from app.trees where id = '00000000-0000-0000-0000-0000000000aa' $$,
  '23503', null,
  'Trungu me persona nuk fshihet drejtpërdrejt'
);

select is_empty(
  $$
    select oid::regclass
    from pg_class
    where oid in ('app.persons'::regclass, 'app.delete_operations'::regclass)
      and pg_get_userbyid(relowner) <> 'app_owner'
  $$,
  'Tabelat i zotëron app_owner'
);

select * from finish();

rollback;
