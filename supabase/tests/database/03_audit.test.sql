begin;

create extension if not exists pgtap with schema extensions;

select plan(13);

-- Të drejtat
select is(
  (select pg_get_userbyid(relowner)::text from pg_class where oid = 'audit.log'::regclass),
  'postgres',
  'audit.log e zotëron postgres, jo app_owner'
);

select is_empty(
  $$
    select r
    from unnest(
      array['anon', 'authenticated', 'service_role', 'app_owner', 'app_system', 'app_admin']
    ) as r
    where has_table_privilege(
      r::name, 'audit.log', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE'
    )
  $$,
  'Rolet e aplikacionit nuk kanë asnjë të drejtë mbi audit.log'
);

select ok(
  has_table_privilege('audit_writer', 'audit.log', 'INSERT')
  and not has_table_privilege('audit_writer', 'audit.log', 'SELECT, UPDATE, DELETE, TRUNCATE'),
  'audit_writer ka vetëm INSERT'
);

select is_empty(
  $$
    select p.oid::regprocedure
    from pg_proc as p
    where p.oid in (
      'audit.current_actor()'::regprocedure,
      'audit.record_change()'::regprocedure
    )
      and pg_get_userbyid(p.proowner) <> 'audit_writer'
  $$,
  'Funksionet e regjistrimit i zotëron audit_writer'
);

select ok(
  not has_schema_privilege('audit_writer', 'audit', 'CREATE'),
  'audit_writer nuk krijon objekte në skemën audit'
);

-- Pandryshueshmëria
select throws_ok(
  'update audit.log set reason = null',
  'P0001', 'audit_log_immutable',
  'UPDATE në audit.log refuzohet'
);

select throws_ok(
  'delete from audit.log',
  'P0001', 'audit_log_immutable',
  'DELETE në audit.log refuzohet'
);

select throws_ok(
  'truncate audit.log',
  'P0001', 'audit_log_immutable',
  'TRUNCATE në audit.log refuzohet'
);

select throws_ok(
  $$
    insert into audit.log
      (tree_id, actor_type, actor_name, table_name, row_id, operation, new)
    values
      (gen_random_uuid(), 'ADMINISTRATOR', 'operatori', 'prove', gen_random_uuid(), 'INSERT', '{}')
  $$,
  '23514', null,
  'Veprimi i administratorit pa arsye dhe referencë refuzohet'
);

-- Regjistrimi, me një tabelë prove që zhduket me rollback
create table app.prove (
  id uuid primary key,
  tree_id uuid,
  emri text
);

create trigger prove_audit
  after insert or update or delete on app.prove
  for each row execute function audit.record_change();

insert into app.prove values (
  '00000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-0000000000aa',
  'Agim'
);

select set_config(
  'request.jwt.claims',
  '{"sub": "00000000-0000-0000-0000-0000000000bb"}',
  true
);

update app.prove set emri = 'Besnik';
delete from app.prove;

select results_eq(
  $$
    select operation, actor_type, old ->> 'emri', new ->> 'emri'
    from audit.log
    where table_name = 'prove'
    order by at
  $$,
  $$
    values
      ('INSERT', 'SYSTEM', null, 'Agim'),
      ('UPDATE', 'USER', 'Agim', 'Besnik'),
      ('DELETE', 'USER', 'Besnik', null)
  $$,
  'Çdo ndryshim regjistrohet me aktorin dhe vlerat e sakta'
);

select is(
  (
    select count(*)::int
    from audit.log
    where actor_type = 'USER'
      and actor_user_id = '00000000-0000-0000-0000-0000000000bb'
      and tree_id = '00000000-0000-0000-0000-0000000000aa'
      and row_id = '00000000-0000-0000-0000-000000000001'
  ),
  2,
  'Regjistrohen ID-ja e përdoruesit, e trungut dhe e rreshtit'
);

-- Pa trung, log-u nuk shkruhet dot, prandaj nuk ndodh as ndryshimi
select throws_ok(
  $$
    insert into app.prove values
      ('00000000-0000-0000-0000-000000000002', null, 'Pa trung')
  $$,
  '23502', null,
  'Kur log-u dështon, ndryshimi refuzohet'
);

select is_empty(
  'select id from app.prove',
  'Nga ndryshimi i refuzuar nuk mbetet asgjë'
);

select * from finish();

rollback;
