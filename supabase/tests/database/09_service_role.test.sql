begin;

create extension if not exists pgtap with schema extensions;

select plan(5);

-- service_role anashkalon RLS-në, prandaj nuk duhet të ketë asnjë të drejtë
-- mbi të dhënat tona. Përdoret vetëm për Storage dhe Auth (Hapi 4, SEC-31).
select is_empty(
  $$
    select s
    from unnest(array['api', 'app', 'system', 'admin', 'audit', 'security']) as s
    where has_schema_privilege('service_role', s, 'USAGE, CREATE')
  $$,
  'service_role nuk hyn në asnjë skemë tonën'
);

select is_empty(
  $$
    select c.oid::regclass
    from pg_class as c
    join pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (
        has_table_privilege('service_role', c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE')
        or has_any_column_privilege('service_role', c.oid, 'SELECT, INSERT, UPDATE')
      )
  $$,
  'service_role nuk ka asnjë të drejtë mbi tabelat'
);

select is_empty(
  $$
    select p.oid::regprocedure
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and has_function_privilege('service_role', p.oid, 'EXECUTE')
  $$,
  'service_role nuk ekzekuton asnjë funksion'
);

select is_empty(
  $$
    select r
    from unnest(array['app_owner', 'audit_writer', 'app_system', 'app_admin']) as r
    where pg_has_role('service_role', r::name, 'MEMBER')
  $$,
  'service_role nuk është anëtar i asnjë roli tonin'
);

-- Të drejtat që do të merrnin objektet e ardhshme
select is_empty(
  $$
    select pg_get_userbyid(d.defaclrole), d.defaclobjtype
    from pg_default_acl as d
    left join pg_namespace as n on n.oid = d.defaclnamespace
    cross join aclexplode(d.defaclacl) as a
    where pg_get_userbyid(d.defaclrole) in ('postgres', 'app_owner', 'audit_writer')
      and a.grantee = 'service_role'::regrole
      and (
        d.defaclnamespace = 0
        or n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      )
  $$,
  'service_role nuk merr të drejta as mbi objektet e ardhshme'
);

select * from finish();

rollback;
