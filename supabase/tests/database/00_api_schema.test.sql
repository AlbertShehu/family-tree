begin;

-- pgTAP instalohet vetëm brenda këtij transaksioni dhe hiqet me rollback.
create extension if not exists pgtap with schema extensions;

select plan(2);

select has_schema('api', 'Skema api ekziston (AR-01)');

select ok(
  not has_schema_privilege('anon', 'api', 'CREATE'),
  'Roli anon nuk mund të krijojë objekte në skemën api'
);

select * from finish();

rollback;
