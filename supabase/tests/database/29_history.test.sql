begin;

create extension if not exists pgtap with schema extensions;

select plan(28);

-- 1. Të drejtat (SEC-31)
select is(
  (
    select array_agg(p order by p)
    from unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) as p
    where has_table_privilege('audit_reader', 'audit.log', p)
  ),
  array['SELECT'], 'audit_reader vetëm lexon audit.log'
);
select is_empty(
  $$
    select r
    from unnest(array[
      'anon', 'authenticated', 'service_role', 'app_owner', 'app_system', 'app_admin', 'audit_writer'
    ]) as r
    where pg_has_role(r::name, 'audit_reader', 'MEMBER')
  $$,
  'Asnjë rol tjetër nuk është anëtar i audit_reader'
);
select is(
  (
    select array_agg(r order by r)
    from unnest(array[
      'anon', 'authenticated', 'service_role', 'app_owner', 'app_system', 'app_admin', 'audit_writer'
    ]) as r
    where has_function_privilege(
      r::name, 'audit.read_log(uuid,uuid,timestamptz,uuid,integer)', 'EXECUTE'
    )
  ),
  array['app_owner'], 'audit.read_log() thirret vetëm nga funksionet e aplikacionit'
);
select ok(
  not has_schema_privilege('audit_reader', 'audit', 'CREATE')
  and not has_schema_privilege('app_owner', 'audit', 'CREATE'),
  'Askush prej tyre nuk krijon objekte në skemën audit'
);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1) dhe Drita (4): Owner te trungu A
--   Besa (2): Viewer te trungu A
--   Cena (3): Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, nr || '@example.test'
from generate_series(1, 4) as nr;

insert into app.profiles (user_id, display_name, language, age_confirmed_at)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, emri, 'sq', now()
from (values (1, 'Agimi'), (2, 'Besa'), (3, 'Cena'), (4, 'Drita')) as v (nr, emri);

\set agim '00000000-0000-0000-0000-000000000001'
\set a '00000000-0000-0000-0000-0000000000aa'
\set b '00000000-0000-0000-0000-0000000000bb'

insert into app.trees (id, name, created_by, updated_by) values
  (:'a', 'Trungu A', :'agim', :'agim'),
  (:'b', 'Trungu B', :'agim', :'agim');

insert into app.memberships (tree_id, user_id, role) values
  (:'a', :'agim', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000004', 'OWNER'),
  (:'a', '00000000-0000-0000-0000-000000000002', 'VIEWER'),
  (:'b', '00000000-0000-0000-0000-000000000003', 'OWNER');

create function pg_temp.hyr(p_nr integer)
returns void
language sql
as $$
  select set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
$$;

create function pg_temp.krijo(p_emri text, p_variantet text[] default '{}')
returns uuid
language sql
as $$
  select api.create_person(
    '00000000-0000-0000-0000-0000000000aa', p_emri, 'Kola', null, null, null, p_variantet,
    'UNKNOWN', 'DECEASED', null, null, null, false, null, null, null, null, false, null, null, null
  );
$$;

create function pg_temp.ndrysho(
  p_id uuid, p_version integer, p_emri text, p_llagapi text, p_variantet text[]
)
returns integer
language sql
as $$
  select api.update_person(
    '00000000-0000-0000-0000-0000000000aa', p_id, p_version, p_emri, 'Kola', null, null,
    p_llagapi, p_variantet, 'UNKNOWN', 'DECEASED', null, null, null, false, null,
    null, null, null, false, null, null, null
  );
$$;

-- Historiku që sheh një përdorues, nga më i riu
create temp table pamjet (rasti text, nr bigint, r jsonb);
grant select, insert on pamjet to authenticated;

create function pg_temp.shiko(
  p_rasti text, p_nr integer, p_item uuid default null, p_version integer default null
)
returns void
language plpgsql
as $$
begin
  perform pg_temp.hyr(p_nr);
  if p_version is null then
    insert into pamjet
    select p_rasti, row_number() over (), to_jsonb(h)
    from api.history('00000000-0000-0000-0000-0000000000aa', p_item) as h;
  else
    insert into pamjet
    select p_rasti, row_number() over (), to_jsonb(h)
    from api.changes_since('00000000-0000-0000-0000-0000000000aa', p_item, p_version) as h;
  end if;
end;
$$;

-- Një rresht për çdo ndryshim: kush, çfarë, personat dhe fushat
create function pg_temp.teksti(p_rasti text)
returns text[]
language sql
as $$
  select array_agg(
    concat_ws(
      ' ', coalesce(r ->> 'actor_name', r ->> 'actor_type'), r ->> 'item_type', r ->> 'action',
      (
        select nullif(string_agg(p ->> 'first_name', '+' order by i), '')
        from jsonb_array_elements(r -> 'persons') with ordinality as v (p, i)
      ),
      r ->> 'account_name',
      (
        select string_agg(
          concat(c ->> 'field', '=', c ->> 'old', '>', c ->> 'new'), ',' order by c ->> 'field'
        )
        from jsonb_array_elements(r -> 'changes') as c
        where c ->> 'field' not in ('gender', 'life_status', 'last_name', 'union_id')
          and not (c ->> 'old' is null and c ->> 'new' = 'false')
      )
    )
    order by nr
  )
  from pamjet
  where rasti = p_rasti
$$;

grant execute on function
  pg_temp.hyr(integer), pg_temp.krijo(text, text[]),
  pg_temp.ndrysho(uuid, integer, text, text, text[]),
  pg_temp.shiko(text, integer, uuid, integer)
to authenticated;

-- 2. Puna e dy Owner-ave
set local role authenticated;
select pg_temp.hyr(1);
select pg_temp.krijo('Gjon', array['Gjok']) as gjon \gset
select pg_temp.krijo('Dile') as dile \gset
select pg_temp.krijo('Luan') as luan \gset
select api.create_union(:'a', :'gjon', :'dile', 'UNKNOWN') as bashkimi \gset
select api.link_parent(:'a', :'gjon', :'luan', 'GENETIC', 'POSSIBLE', :'bashkimi') as lidhja \gset
select pg_temp.shiko('krijimi', 1, :'gjon');

select pg_temp.hyr(4);
select pg_temp.ndrysho(:'gjon', 1, 'Gjon', 'Kodra', array['Gjok']);
select pg_temp.ndrysho(:'gjon', 2, 'Gjon', 'Kodra', array['Gjonë']);
-- E njëjta vlerë: nuk ka çfarë të shënohet
select pg_temp.ndrysho(:'gjon', 3, 'Gjon', 'Kodra', array['Gjonë']);
select pg_temp.hyr(1);
select pg_temp.ndrysho(:'gjon', 3, 'Gjoni', 'Kodra', array['Gjonë']);
select api.update_link(:'a', :'lidhja', 1, 'GENETIC', 'CONFIRMED', :'bashkimi');

select pg_temp.shiko('pas 1', 1, :'gjon', 1);
select pg_temp.shiko('pas 2', 1, :'gjon', 2);
select pg_temp.shiko('pas 3', 1, :'gjon', 3);
select pg_temp.shiko('pas 4', 1, :'gjon', 4);
select pg_temp.shiko('lidhja pas 1', 4, :'lidhja', 1);
select pg_temp.shiko('viewer pas 1', 2, :'gjon', 1);
select pg_temp.shiko('i huaj pas 1', 3, :'gjon', 1);

select pg_temp.hyr(1);
select api.delete_person(:'a', :'gjon', 4, 2) as operacioni \gset
select pg_temp.shiko('fshirja pas 4', 1, :'gjon', 4);
select pg_temp.shiko('fshirja', 1, :'gjon');
select count(*) from api.restore_operation(:'a', :'operacioni');
select pg_temp.shiko('rikthimi', 1, :'gjon');
select pg_temp.shiko('luani', 1, :'luan');
select pg_temp.shiko('viewer', 2);
select pg_temp.shiko('i huaj', 3);
select pg_temp.shiko('viewer, gjoni', 2, :'gjon');
reset role;

select is(
  pg_temp.teksti('krijimi'),
  array[
    'Agimi LINK CREATE Gjon+Luan certainty=>POSSIBLE,type=>GENETIC',
    'Agimi UNION CREATE ' || case when :'gjon'::uuid < :'dile'::uuid then 'Gjon+Dile' else 'Dile+Gjon' end
      || ' type=>UNKNOWN',
    'Agimi NAME_VARIANT CREATE Gjon name=>Gjok',
    'Agimi PERSON CREATE Gjon first_name=>Gjon'
  ],
  'Historiku i një personi përfshin variantet, bashkimet dhe lidhjet e tij, nga më i riu'
);

-- 3. Detajet e një version_conflict (FR-18)
select is(
  pg_temp.teksti('pas 1'),
  array[
    'Agimi PERSON UPDATE Gjoni first_name=Gjon>Gjoni',
    'Drita NAME_VARIANT CREATE Gjoni name=>Gjonë',
    'Drita NAME_VARIANT DELETE Gjoni name=Gjok>',
    'Drita PERSON UPDATE Gjoni llagap=>Kodra'
  ],
  'Pas versionit 1: kush ndryshoi çfarë, edhe variantet, pa rreshta bosh'
);
select is(
  pg_temp.teksti('pas 2'),
  array[
    'Agimi PERSON UPDATE Gjoni first_name=Gjon>Gjoni',
    'Drita NAME_VARIANT CREATE Gjoni name=>Gjonë',
    'Drita NAME_VARIANT DELETE Gjoni name=Gjok>'
  ],
  'Pas versionit 2, që ndryshoi vetëm variantet'
);
select is(
  pg_temp.teksti('pas 3'), array['Agimi PERSON UPDATE Gjoni first_name=Gjon>Gjoni'],
  'Pas versionit 3: variantet e një ruajtjeje më të vjetër nuk kthehen'
);
select is(pg_temp.teksti('pas 4'), null, 'Me versionin e fundit nuk ka çfarë të tregohet');
select is(
  pg_temp.teksti('lidhja pas 1'),
  array['Agimi LINK UPDATE Gjoni+Luan certainty=POSSIBLE>CONFIRMED'], 'Njësoj për një lidhje'
);
select is(pg_temp.teksti('viewer pas 1'), null, 'Viewer-i nuk merr detaje');
select is(pg_temp.teksti('i huaj pas 1'), null, 'As i huaji');

-- 4. Fshirja dhe rikthimi
select is(
  pg_temp.teksti('fshirja pas 4'), array['Agimi PERSON DELETE Gjoni'],
  'Kur dikush e fshiu ndërkohë, shihet fshirja'
);
select set_eq(
  $$ select unnest((pg_temp.teksti('fshirja'))[1:3]) like 'Agimi % DELETE %' $$, array[true],
  'Personi, bashkimi dhe lidhja kalojnë në kosh'
);
select is(
  (
    select count(distinct r ->> 'operation_id') || ' ' || count(*)
    from pamjet where rasti = 'rikthimi' and r ->> 'action' in ('DELETE', 'RESTORE')
      and r ->> 'item_type' <> 'NAME_VARIANT'
  ),
  '1 6', 'Fshirja dhe rikthimi mbajnë të njëjtin operacion'
);
select is(
  (
    select count(*)::int
    from pamjet
    where rasti = 'rikthimi' and r ->> 'action' = 'RESTORE' and r -> 'changes' = '[]'
  ),
  3, 'Rikthimi nuk ka fusha teknike'
);
select is(
  (select array_agg(distinct r ->> 'item_type' order by r ->> 'item_type') from pamjet where rasti = 'luani'),
  array['LINK', 'PERSON'], 'Te fëmija shihen vetëm ai dhe lidhjet e tij'
);

-- 5. Kush e sheh
select is(pg_temp.teksti('viewer'), null, 'Viewer-i nuk e sheh historikun');
select is(pg_temp.teksti('viewer, gjoni'), null, 'As për një person');
select is(pg_temp.teksti('i huaj'), null, 'As Owner-i i një trungu tjetër');

-- 6. Operatori, sistemi dhe një llogari e fshirë
insert into audit.log (
  tree_id, actor_type, actor_name, reason, reference, table_name, row_id, operation, old, new
)
select
  :'a', 'ADMINISTRATOR', 'operatori-7', 'Kërkesë GDPR', 'REF-1', 'persons', :'luan', 'UPDATE',
  to_jsonb(p), to_jsonb(p) || '{"restricted_by_operator": true, "version": 2}'
from app.persons as p where p.id = :'luan';
insert into audit.log (tree_id, actor_type, actor_user_id, table_name, row_id, operation, old, new)
values (
  :'a', 'USER', '00000000-0000-0000-0000-000000000009', 'trees', :'a', 'UPDATE',
  '{"id": "x", "name": "Trungu"}', '{"id": "x", "name": "Trungu A"}'
);
update app.memberships set role = 'OWNER'
where user_id = '00000000-0000-0000-0000-000000000002' and tree_id = :'a';

set local role authenticated;
select pg_temp.shiko('trungu', 1);
select pg_temp.shiko('operatori', 1, :'luan', 1);
reset role;

select is(
  (pg_temp.teksti('trungu'))[2:3],
  array[
    'USER TREE UPDATE name=Trungu>Trungu A',
    'ADMINISTRATOR PERSON UPDATE Luan restricted_by_operator=false>true'
  ],
  'Një llogari e fshirë dhe operatori nuk kanë emër'
);
select is(
  (pg_temp.teksti('operatori'))[1],
  'ADMINISTRATOR PERSON UPDATE Luan restricted_by_operator=false>true',
  'Edhe në një konflikt shihet që e ndryshoi operatori'
);
select is_empty(
  $$ select r from pamjet where r::text ~ 'operatori-7|GDPR|REF-1' $$,
  'Emri, arsyeja dhe referenca e operatorit nuk kthehen askund'
);
select ok(
  (pg_temp.teksti('trungu'))[1] ~ ' MEMBER UPDATE Besa role=VIEWER>OWNER$',
  'Ndryshimi i rolit tregon llogarinë'
);

-- 7. Fushat e një rreshti
select is(
  (select array_agg(k order by k) from jsonb_object_keys((select r from pamjet limit 1)) as k),
  array[
    'account_name', 'action', 'actor_name', 'actor_type', 'at', 'changes', 'id', 'item_id',
    'item_type', 'operation_id', 'persons'
  ],
  'Nuk kthehet ID-ja e llogarisë, arsyeja ose referenca'
);

-- 8. Faqet
insert into audit.log (at, tree_id, actor_type, actor_name, table_name, row_id, operation, new)
select
  -- Çdo dy rreshta kanë të njëjtën kohë
  '2020-01-01'::timestamptz + (nr / 2) * interval '1 second', :'b', 'SYSTEM', 'prove', 'persons',
  gen_random_uuid(), 'INSERT', '{}'
from generate_series(1, 120) as nr;
-- Merr faqe derisa njëra të jetë bosh
create temp table faqet (nr integer, id uuid);
grant select, insert on faqet to authenticated;
create function pg_temp.lexo_faqet(p_tree_id uuid)
returns void
language plpgsql
as $$
declare
  fundi record;
begin
  perform pg_temp.hyr(3);
  for faqja in 1 .. 10 loop
    if faqja = 1 then
      insert into faqet select 1, h.id from api.history(p_tree_id) as h;
      select h.at, h.id into fundi from api.history(p_tree_id) as h order by h.at, h.id limit 1;
    else
      insert into faqet
      select faqja, h.id from api.history(p_tree_id, null, fundi.at, fundi.id) as h;
      select h.at, h.id into fundi
      from api.history(p_tree_id, null, fundi.at, fundi.id) as h order by h.at, h.id limit 1;
    end if;
    exit when fundi.id is null;
  end loop;
end;
$$;
grant execute on function pg_temp.lexo_faqet(uuid) to authenticated;
set local role authenticated;
select pg_temp.lexo_faqet(:'b');
reset role;
select is(
  (select array_agg(sa order by nr) from (select nr, count(*)::int as sa from faqet group by nr) as f),
  (
    select array[50, 50, count(*)::int - 100] from audit.log where tree_id = :'b'
  ),
  'Çdo faqe ka 50 rreshta, dhe e fundit pjesën tjetër'
);
select is(
  (select count(distinct id)::int from faqet),
  (select count(*)::int from audit.log where tree_id = :'b'),
  'Asnjë rresht nuk humbet ose përsëritet mes faqeve'
);

-- 9. Pa person ose pa version nuk ka krahasim
set local role authenticated;
select pg_temp.hyr(1);
select count(*) as pa_version from api.changes_since(:'a', :'gjon', null) \gset
select count(*) as pa_person from api.changes_since(:'a', null, 1) \gset
reset role;
select is(array[:'pa_version'::int, :'pa_person'::int], array[0, 0], 'Të dy vlerat janë të detyrueshme');

select * from finish();

rollback;
