begin;

create extension if not exists pgtap with schema extensions;

select plan(9);

-- Skemat
select is_empty(
  $$
    select s
    from unnest(array['api', 'app', 'system', 'admin', 'audit', 'security']) as s
    where to_regnamespace(s) is null
  $$,
  'Të gjitha skemat ekzistojnë'
);

select is_empty(
  $$
    select nspname
    from pg_namespace
    where nspname in ('api', 'app', 'system', 'admin')
      and pg_get_userbyid(nspowner) <> 'app_owner'
  $$,
  'Skemat api, app, system dhe admin i zotëron app_owner'
);

-- Rolet
select is(
  (
    select count(*)::int
    from pg_roles
    where rolname in ('app_owner', 'audit_writer', 'audit_reader', 'app_system', 'app_admin')
  ),
  5,
  'Të pesë rolet ekzistojnë'
);

select is_empty(
  $$
    select rolname
    from pg_roles
    where rolname in ('app_owner', 'audit_writer', 'audit_reader', 'app_system', 'app_admin')
      and (rolcanlogin or rolsuper or rolbypassrls)
  $$,
  'Asnjë rol nuk ka login, superuser ose bypassrls'
);

-- Qasja te skemat e brendshme
select is_empty(
  $$
    select r, s
    from unnest(array['anon', 'service_role']) as r
    cross join unnest(array['app', 'system', 'admin', 'audit', 'security']) as s
    where has_schema_privilege(r::name, s, 'USAGE, CREATE')
  $$,
  'anon dhe service_role nuk kanë qasje te skemat e brendshme'
);

-- app mungon me qëllim: leximet nën RLS do të kërkojnë USAGE për authenticated
select is_empty(
  $$
    select s
    from unnest(array['system', 'admin', 'audit', 'security']) as s
    where has_schema_privilege('authenticated', s, 'USAGE, CREATE')
  $$,
  'authenticated nuk ka qasje te system, admin, audit dhe security'
);

-- Funksionet e reja lindin të mbyllura
set local role app_owner;
create function api.probe_owner() returns int language sql as 'select 1';
reset role;
create function api.probe_postgres() returns int language sql as 'select 1';

select is_empty(
  $$
    select p.proname, r
    from pg_proc as p
    cross join unnest(
      array['anon', 'authenticated', 'service_role', 'app_system', 'app_admin']
    ) as r
    where p.proname in ('probe_owner', 'probe_postgres')
      and has_function_privilege(r::name, p.oid, 'EXECUTE')
  $$,
  'Një funksion i ri nuk ekzekutohet nga asnjë rol pa grant'
);

select is(
  (
    select count(*)::int
    from pg_default_acl as d
    where d.defaclnamespace = 0
      and d.defaclobjtype = 'f'
      and pg_get_userbyid(d.defaclrole) in ('postgres', 'app_owner', 'audit_writer')
      and not exists (
        select 1 from aclexplode(d.defaclacl) as a where a.grantee = 0
      )
  ),
  3,
  'PUBLIC nuk merr EXECUTE nga asnjë prej tre roleve që krijojnë funksione'
);

-- GraphQL
select is_empty(
  $$ select extname from pg_extension where extname = 'pg_graphql' $$,
  'Zgjerimi pg_graphql nuk ekziston'
);

select * from finish();

rollback;
