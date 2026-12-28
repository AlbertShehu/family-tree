begin;

create extension if not exists pgtap with schema extensions;

select plan(29);

-- Të dhëna sintetike, që zhduken me rollback:
--   Agimi (1): Owner te trungu A
--   Besa (2): Viewer te trungu A
--   Cena (3): Owner te trungu B, nuk lidhet me trungun A
insert into auth.users (id, email)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, nr || '@example.test'
from generate_series(1, 3) as nr;

insert into app.profiles (user_id, display_name, language, age_confirmed_at)
select format('00000000-0000-0000-0000-00000000000%s', nr)::uuid, 'Emri', 'sq', now()
from generate_series(1, 3) as nr;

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

-- Emri është çelësi i personit në këtë test
create function pg_temp.p(p_emri text)
returns uuid
language sql
immutable
as $$ select md5(p_emri)::uuid $$;

insert into app.persons (
  id, tree_id, first_name, last_name, gender, life_status, birth_year, notes, created_by, updated_by
)
select pg_temp.p(emri), :'a', emri, 'Kola', gjinia, statusi, viti, 'Shënim', :'agim', :'agim'
from (values
  ('Gjon',  'MALE',   'DECEASED', 1900),
  ('Dile',  'FEMALE', 'DECEASED', 1905),
  ('Marta', 'FEMALE', 'DECEASED', 1910),
  ('Pal',   'MALE',   'DECEASED', 1903),
  -- Fëmijët e Gjonit
  ('Luan',  'MALE',   'DECEASED', 1930),
  ('Vera',  'FEMALE', 'DECEASED', 1932),
  ('Arta',  'FEMALE', 'DECEASED', 1940),
  ('Ndue',  'MALE',   'DECEASED', 1934),
  ('Zef',   'MALE',   'DECEASED', 1936),
  ('Kol',   'MALE',   'ALIVE',    1950),
  ('Lek',   'MALE',   'ALIVE',    1952),
  ('Mira',  'FEMALE', 'DECEASED', 1938)
) as v (emri, gjinia, statusi, viti);

\set u '00000000-0000-0000-0000-0000000000c1'
insert into app.unions (
  id, tree_id, partner_a_id, partner_b_id, type, created_by, updated_by
) values (
  :'u', :'a', least(pg_temp.p('Gjon'), pg_temp.p('Dile')),
  greatest(pg_temp.p('Gjon'), pg_temp.p('Dile')), 'MARRIAGE', :'agim', :'agim'
);

insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, union_id, deleted_at, delete_op_id,
  created_by, updated_by
)
select
  :'a', pg_temp.p(prindi), pg_temp.p(femija), lloji, siguria, bashkimi::uuid,
  case when ne_kosh then now() end, case when ne_kosh then :'op'::uuid end, :'agim', :'agim'
from (values
  ('Gjon',  'Luan', 'GENETIC',     'CONFIRMED', :'u',  false),
  ('Dile',  'Luan', 'GENETIC',     'CONFIRMED', :'u',  false),
  -- I njëjti çift
  ('Gjon',  'Vera', 'GENETIC',     'CONFIRMED', :'u',  false),
  ('Dile',  'Vera', 'GESTATIONAL', 'CONFIRMED', :'u',  false),
  -- Vetëm babai i përbashkët, i birësuar
  ('Gjon',  'Arta', 'ADOPTIVE',    'CONFIRMED', null,  false),
  ('Marta', 'Arta', 'GENETIC',     'CONFIRMED', null,  false),
  -- Këta nuk janë vëllezër sipas FR-23
  ('Gjon',  'Ndue', 'STEP',        'CONFIRMED', null,  false),
  ('Gjon',  'Zef',  'GENETIC',     'POSSIBLE',  null,  false),
  ('Gjon',  'Mira', 'GENETIC',     'CONFIRMED', null,  true),
  -- Të gjallët: Koli është gjenetik, Leka është thjeshtër
  ('Gjon',  'Kol',  'GENETIC',     'CONFIRMED', null,  false),
  ('Gjon',  'Lek',  'STEP',        'CONFIRMED', null,  false),
  -- Koli ka katër prindër
  ('Dile',  'Kol',  'GESTATIONAL', 'CONFIRMED', null,  false),
  ('Marta', 'Kol',  'ADOPTIVE',    'CONFIRMED', null,  false),
  ('Pal',   'Kol',  'ADOPTIVE',    'POSSIBLE',  null,  false)
) as v (prindi, femija, lloji, siguria, bashkimi, ne_kosh);

-- Kush e bën kërkesën
create function pg_temp.hyr(p_nr integer)
returns void
language sql
as $$
  select set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
$$;

-- Vëllezërit në një rresht, me yll kur vetëm prindi është i përbashkët
create function pg_temp.vellezer(p_nr integer, p_emri text)
returns text
language plpgsql
as $$
begin
  perform pg_temp.hyr(p_nr);
  return coalesce(
    (
      select string_agg(
        s.first_name || case s.relation when 'CONFIRMED' then '' when 'SHARED_PARENT' then '*' end, ' '
      )
      from api.siblings('00000000-0000-0000-0000-0000000000aa', pg_temp.p(p_emri)) as s
    ),
    'asnjë'
  );
end;
$$;

create function pg_temp.profili(p_nr integer, p_emri text)
returns jsonb
language plpgsql
as $$
begin
  perform pg_temp.hyr(p_nr);
  return api.get_person('00000000-0000-0000-0000-0000000000aa', pg_temp.p(p_emri));
end;
$$;

-- Emri dhe lidhja e çdo të afërmi, në renditjen që kthen funksioni
create function pg_temp.te_afermit(p_profili jsonb, p_lista text)
returns text
language sql
as $$
  select coalesce(
    string_agg(
      concat_ws(
        '/', i -> 'person' ->> 'first_name', i -> 'connection' ->> 'type',
        i -> 'connection' ->> 'certainty', right(i -> 'connection' ->> 'union_id', 2)
      ),
      ' ' order by nr
    ),
    'asnjë'
  )
  from jsonb_array_elements(p_profili -> p_lista) with ordinality as v (i, nr);
$$;

-- Funksionet thirren si një përdorues i vërtetë
create temp table profilet (kush text, emri text, p jsonb);
grant select, insert on profilet to authenticated;
grant execute on function
  pg_temp.p(text), pg_temp.hyr(integer), pg_temp.vellezer(integer, text),
  pg_temp.profili(integer, text)
to authenticated;

set local role authenticated;
insert into profilet
select k.kush, e.emri, pg_temp.profili(k.nr, e.emri)
from (values ('owner', 1), ('viewer', 2), ('i huaj', 3)) as k (kush, nr)
cross join unnest(array['Gjon', 'Luan', 'Kol']) as e (emri);

select pg_temp.vellezer(1, 'Luan') as owner_luan \gset
select pg_temp.vellezer(2, 'Luan') as viewer_luan \gset
select pg_temp.vellezer(1, 'Kol') as owner_kol \gset
select pg_temp.vellezer(2, 'Kol') as viewer_kol \gset
select pg_temp.vellezer(2, 'Lek') as viewer_lek \gset
select pg_temp.vellezer(1, 'Ndue') as owner_ndue \gset
select pg_temp.vellezer(2, 'Ndue') as viewer_ndue \gset
select pg_temp.vellezer(1, 'Mira') as owner_mira \gset
select pg_temp.vellezer(3, 'Luan') as i_huaj_luan \gset
reset role;

-- 1. Vëllezërit (FR-23)
select is(:'owner_luan'::text, 'Vera Arta Kol', 'Owner-i sheh vëllezërit sipas FR-23, sipas vitit');
select is(:'owner_kol'::text, 'Luan Vera Arta', 'Disa prindër të përbashkët japin një rresht');
select is(:'owner_ndue'::text, 'asnjë', 'Lidhja STEP nuk krijon vëllazëri');
select is(:'owner_mira'::text, 'asnjë', 'Lidhja në kosh nuk krijon vëllazëri');
select is(:'i_huaj_luan'::text, 'asnjë', 'I huaji nuk sheh vëllezër');

-- 2. Viewer-i nuk e kupton nga lista kush është thjeshtër
select is(
  :'viewer_luan'::text, 'Vera Arta Kol* Lek*',
  'Koli gjenetik dhe Leka thjeshtër duken njësoj për Viewer-in'
);
select is(
  :'viewer_kol'::text, 'Luan* Vera* Arta* Lek*',
  'Kur vetë personi është i maskuar, asnjë vëlla nuk konfirmohet'
);
select is(
  :'viewer_lek'::text, 'Luan* Vera* Arta* Kol*',
  'Thjeshtri i maskuar merr të njëjtën listë'
);
select is(:'viewer_ndue'::text, 'asnjë', 'Një lidhje STEP e dukshme nuk jep vëllezër');

-- 3. Profili
select is(
  (select pg_temp.te_afermit(p, 'parents') from profilet where kush = 'owner' and emri = 'Kol'),
  'Dile/GESTATIONAL/CONFIRMED Gjon/GENETIC/CONFIRMED Marta/ADOPTIVE/CONFIRMED Pal/ADOPTIVE/POSSIBLE',
  'Owner-i sheh të katër prindërit me llojin e tyre'
);
select is(
  (select pg_temp.te_afermit(p, 'parents') from profilet where kush = 'viewer' and emri = 'Kol'),
  'Dile Gjon Marta Pal', 'Viewer-i i sheh pa lloj, të renditur sipas emrit'
);
select is(
  (select pg_temp.te_afermit(p, 'children') from profilet where kush = 'viewer' and emri = 'Gjon'),
  'Arta/ADOPTIVE/CONFIRMED Kol Lek Luan/GENETIC/CONFIRMED/c1 Ndue/STEP/CONFIRMED '
    'Vera/GENETIC/CONFIRMED/c1 Zef/GENETIC/POSSIBLE',
  'Te fëmijët maskohen vetëm lidhjet e të gjallëve'
);
select is(
  (select pg_temp.te_afermit(p, 'partners') from profilet where kush = 'viewer' and emri = 'Gjon'),
  'Dile/MARRIAGE', 'Partneri dhe lloji i bashkimit'
);
select is(
  (
    select pg_temp.te_afermit(p, 'children') || ', ' || pg_temp.te_afermit(p, 'partners')
    from profilet where kush = 'owner' and emri = 'Luan'
  ),
  'asnjë, asnjë', 'Pa fëmijë dhe pa partner kthehen lista bosh'
);

-- 4. Asnjë fushë tepër
select is(
  (
    select jsonb_strip_nulls(p -> 'person') - 'id' - 'tree_id'
    from profilet where kush = 'viewer' and emri = 'Kol'
  ),
  '{
    "first_name": "Kol", "last_name": "Kola", "gender": "MALE", "birth_year": 1950,
    "birth_approximate": false, "is_masked": true, "are_parents_hidden": false
  }'::jsonb,
  'Profili i një të gjalli ka vetëm fushat e SEC-34'
);
select is(
  (select p -> 'person' ->> 'notes' from profilet where kush = 'owner' and emri = 'Kol'),
  'Shënim', 'Owner-i sheh edhe shënimet'
);
select is(
  (select p -> 'person' ->> 'notes' from profilet where kush = 'viewer' and emri = 'Gjon'),
  null, 'Viewer-i nuk i sheh, as për të vdekurit'
);
select is(
  (
    select jsonb_strip_nulls(i -> 'connection') - 'id' - 'tree_id' - 'parent_id' - 'child_id'
    from profilet, jsonb_array_elements(p -> 'children') as i
    where kush = 'viewer' and emri = 'Gjon' and i -> 'person' ->> 'first_name' = 'Lek'
  ),
  '{"is_masked": true, "is_union_masked": true}'::jsonb,
  'Një lidhje e maskuar tregon vetëm që është e fshehur'
);
select is(
  (
    select array_agg(distinct k order by k)
    from profilet, jsonb_array_elements(p -> 'children') as i, jsonb_object_keys(i -> 'person') as k
  ),
  array['birth_year', 'death_year', 'first_name', 'gender', 'id', 'is_masked', 'last_name'],
  'Të afërmit kanë vetëm shtatë fusha'
);

-- 5. Kur nuk ka profil
select is(
  (select count(p)::int from profilet where kush = 'i huaj'), 0, 'I huaji nuk merr asnjë profil'
);

update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p('Vera');

set local role authenticated;
select coalesce(pg_temp.profili(1, 'Vera')::text, 'bosh') as ne_kosh \gset
select coalesce(pg_temp.profili(1, 'Askush')::text, 'bosh') as nuk_ekziston \gset
reset role;

select is(:'ne_kosh'::text, 'bosh', 'Personi në kosh nuk ka profil');
select is(:'nuk_ekziston'::text, 'bosh', 'Personi që nuk ekziston duket njësoj');

-- 6. Kufizimi i fsheh Viewer-it të gjithë prindërit (SEC-35). Luani ka dy prindër,
-- Pali asnjë. Njëri kufizohet nga operatori, tjetri nga Owner-i.
update app.persons set restricted_by_operator = true where id = pg_temp.p('Luan');
update app.persons set restricted_by_owner = true where id = pg_temp.p('Pal');

set local role authenticated;
insert into profilet
select k.kush || ', kufizim', e.emri, pg_temp.profili(k.nr, e.emri)
from (values ('owner', 1), ('viewer', 2)) as k (kush, nr)
cross join unnest(array['Gjon', 'Luan', 'Pal', 'Kol']) as e (emri);
select pg_temp.vellezer(2, 'Luan') as viewer_luan_i_kufizuar \gset
select pg_temp.vellezer(2, 'Arta') as viewer_arta \gset
reset role;

select results_eq(
  $$
    select emri, p -> 'person' ->> 'are_parents_hidden', pg_temp.te_afermit(p, 'parents')
    from profilet where kush = 'viewer, kufizim' and emri in ('Luan', 'Pal') order by emri
  $$,
  $$ values ('Luan', 'true', 'asnjë'), ('Pal', 'true', 'asnjë') $$,
  'Me dy prindër ose me asnjë, profili i një të kufizuari duket njësoj'
);
select is(
  (
    select pg_temp.te_afermit(p, 'parents')
    from profilet where kush = 'owner, kufizim' and emri = 'Luan'
  ),
  'Dile/GENETIC/CONFIRMED/c1 Gjon/GENETIC/CONFIRMED/c1', 'Owner-i i sheh prindërit si më parë'
);
select is(
  (
    select pg_temp.te_afermit(p, 'children')
    from profilet where kush = 'viewer, kufizim' and emri = 'Gjon'
  ),
  'Arta/ADOPTIVE/CONFIRMED Kol Lek Ndue/STEP/CONFIRMED Zef/GENETIC/POSSIBLE',
  'I kufizuari nuk del as te fëmijët e prindit'
);
select is(
  (
    select pg_temp.te_afermit(p, 'children')
    from profilet where kush = 'viewer, kufizim' and emri = 'Pal'
  ),
  'Kol', 'Fëmijët e një të kufizuari mbeten të dukshëm'
);
select is(
  (
    select pg_temp.te_afermit(p, 'parents')
    from profilet where kush = 'viewer, kufizim' and emri = 'Kol'
  ),
  'Dile Gjon Marta Pal', 'Një prind i kufizuar mbetet i dukshëm te fëmija i tij'
);
select is(:'viewer_luan_i_kufizuar'::text, 'asnjë', 'I kufizuari nuk ka vëllezër për Viewer-in');
select is(:'viewer_arta'::text, 'Kol* Lek*', 'As vëllezërit nuk e tregojnë të kufizuarin');

select * from finish();

rollback;
