begin;

create extension if not exists pgtap with schema extensions;

select plan(11);

-- Të dhëna sintetike, që zhduken me rollback: Gjoni dhe Dilja te trungu A
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'a@example.test');

insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('00000000-0000-0000-0000-000000000001', 'Agim', 'sq', now());

insert into app.trees (id, name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000aa', 'Trungu A',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000bb', 'Trungu B',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

insert into app.persons (id, tree_id, first_name, created_by, updated_by) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000aa', 'Gjon',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000aa', 'Dile',
   '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001');

-- Shton një variant. Kthen kodin e gabimit ose 'ok'.
create function pg_temp.shto(
  p_name text,
  p_person_id uuid default '00000000-0000-0000-0000-0000000000f1',
  p_tree_id uuid default '00000000-0000-0000-0000-0000000000aa'
)
returns text
language plpgsql
as $$
begin
  insert into app.person_name_variants (tree_id, person_id, name, created_by)
  values (p_tree_id, p_person_id, p_name, '00000000-0000-0000-0000-000000000001');
  return 'ok';
exception
  when others then return sqlstate;
end;
$$;

-- 1. Të drejtat dhe pronësia
select is_empty(
  $$
    select r
    from unnest(array['anon', 'authenticated', 'service_role']) as r
    where has_any_column_privilege(
      r::name, 'app.person_name_variants', 'SELECT, INSERT, UPDATE'
    )
  $$,
  'Asnjë rol i API-së nuk ka të drejta mbi variantet'
);

select is(
  (
    select pg_get_userbyid(relowner)::text
    from pg_class
    where oid = 'app.person_name_variants'::regclass
  ),
  'app_owner',
  'Tabelën e zotëron app_owner'
);

-- 2. Vlerat
select is(pg_temp.shto('Gjoni'), 'ok', 'Varianti shtohet');
select is(pg_temp.shto('Gjoni'), '23505', 'I njëjti variant për të njëjtin person refuzohet');
select is(
  pg_temp.shto('Gjoni', '00000000-0000-0000-0000-0000000000f2'), 'ok',
  'I njëjti variant lejohet për një person tjetër'
);
select is(pg_temp.shto(''), '23514', 'Varianti bosh refuzohet');
select is(pg_temp.shto('Gjoni '), '23514', 'Hapësira në fund refuzohet');
select is(pg_temp.shto(repeat('a', 101)), '23514', 'Varianti me 101 karaktere refuzohet');

-- 3. Ndarja e trungjeve
select is(
  pg_temp.shto(
    'Gjoka',
    '00000000-0000-0000-0000-0000000000f1',
    '00000000-0000-0000-0000-0000000000bb'
  ),
  '23503', 'Varianti në një trung tjetër nga personi refuzohet'
);

select throws_ok(
  $$ delete from app.persons where id = '00000000-0000-0000-0000-0000000000f1' $$,
  '23503', null,
  'Personi me variante nuk fshihet drejtpërdrejt'
);

-- 4. Audit-i
select set_config(
  'request.jwt.claims', '{"sub": "00000000-0000-0000-0000-000000000001"}', true
);

delete from app.person_name_variants
where person_id = '00000000-0000-0000-0000-0000000000f1';

select results_eq(
  $$
    select operation, actor_type, coalesce(new, old) ->> 'name'
    from audit.log
    where table_name = 'person_name_variants'
      and coalesce(new, old) ->> 'person_id' = '00000000-0000-0000-0000-0000000000f1'
    order by at
  $$,
  $$ values ('INSERT', 'SYSTEM', 'Gjoni'), ('DELETE', 'USER', 'Gjoni') $$,
  'Shtimi dhe heqja mbeten te audit-i'
);

select * from finish();

rollback;

