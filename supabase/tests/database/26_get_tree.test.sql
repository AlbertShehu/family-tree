begin;

create extension if not exists pgtap with schema extensions;

select plan(25);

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

-- Zefi ka dy fëmijë, Gjonin dhe Palin. Gjoni ka Luanin me Dilen dhe Ndueun me Prendën.
-- Luani ka Kolin me Artën, dhe Arta është mbesa e Palit: Zefi arrihet nga dy degë.
-- Koli është gjallë. Vetja nuk ka asnjë të afërm.
insert into app.persons (id, tree_id, first_name, life_status, birth_year, created_by, updated_by)
select pg_temp.p(emri), :'a', emri, case when emri = 'Kol' then 'ALIVE' else 'DECEASED' end, 1950,
  :'agim', :'agim'
from unnest(array[
  'Zef', 'Gjon', 'Pal', 'Dile', 'Prenda', 'Luan', 'Ndue', 'Vera', 'Arta', 'Kol', 'Vetja'
]) as emri;

insert into app.unions (tree_id, partner_a_id, partner_b_id, type, created_by, updated_by)
select :'a', least(pg_temp.p(x), pg_temp.p(y)), greatest(pg_temp.p(x), pg_temp.p(y)),
  'MARRIAGE', :'agim', :'agim'
from (values ('Gjon', 'Dile'), ('Gjon', 'Prenda'), ('Luan', 'Arta')) as v (x, y);

insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
)
select :'a', pg_temp.p(prindi), pg_temp.p(femija), 'GENETIC', 'CONFIRMED', :'agim', :'agim'
from (values
  ('Zef', 'Gjon'), ('Zef', 'Pal'), ('Gjon', 'Luan'), ('Dile', 'Luan'),
  ('Gjon', 'Ndue'), ('Prenda', 'Ndue'), ('Pal', 'Vera'), ('Vera', 'Arta'),
  ('Luan', 'Kol'), ('Arta', 'Kol')
) as v (prindi, femija);

create function pg_temp.trungu(p_nr integer, p_emri text, p_steps integer)
returns jsonb
language plpgsql
as $$
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  return api.get_tree('00000000-0000-0000-0000-0000000000aa', pg_temp.p(p_emri), p_steps);
end;
$$;

-- Çdo person: emri, brezi, dhe +p, +f, +m kur ka ende prindër, fëmijë ose partnerë
create function pg_temp.personat(p_trungu jsonb)
returns text
language sql
as $$
  select string_agg(
    concat(
      i ->> 'first_name', i ->> 'generation',
      case when (i -> 'has_more_parents')::boolean then '+p' end,
      case when (i -> 'has_more_children')::boolean then '+f' end,
      case when (i -> 'has_more_partners')::boolean then '+m' end
    ),
    ' ' order by nr
  )
  from jsonb_array_elements(p_trungu -> 'persons') with ordinality as v (i, nr);
$$;

create temp table trungjet (rasti text, t jsonb);
grant insert on trungjet to authenticated;
grant execute on function pg_temp.p(text), pg_temp.trungu(integer, text, integer) to authenticated;

set local role authenticated;
insert into trungjet
select concat_ws(' ', v.kush, v.emri, v.hapat), pg_temp.trungu(v.nr, v.emri, v.hapat)
from (values
  ('owner', 1, 'Luan', 1), ('owner', 1, 'Luan', 2), ('owner', 1, 'Luan', 3), ('owner', 1, 'Gjon', 1),
  ('owner', 1, 'Dile', 1),
  ('owner', 1, 'Kol', 4), ('owner', 1, 'Vetja', 3), ('owner', 1, 'Luan', 0), ('owner', 1, 'Luan', null),
  ('owner', 1, 'Luan', 99), ('viewer', 2, 'Luan', 1), ('viewer', 2, 'Kol', 1),
  ('i huaj', 3, 'Luan', 3), ('owner', 1, 'Askush', 3)
) as v (kush, nr, emri, hapat);
reset role;

create function pg_temp.rasti(p_rasti text)
returns jsonb
language sql
as $$ select t from trungjet where rasti = p_rasti $$;

-- 1. Hapat, brezat dhe shenjat për ngarkim
select is(
  pg_temp.personat(pg_temp.rasti('owner Luan 1')),
  'Dile-1 Gjon-1+p+f Prenda-1+f Vera-1+p Arta0 Luan0 Kol1',
  'Një hap: prindërit dhe fëmijët e Luanit dhe të Artës, me partnerët e tyre'
);
select is(
  pg_temp.personat(pg_temp.rasti('owner Luan 2')),
  'Pal-2 Zef-2 Dile-1 Gjon-1 Prenda-1 Vera-1 Arta0 Luan0 Ndue0 Kol1',
  'Dy hapa: gjithë trungu, pa asnjë shenjë. Zefi merr brezin e degës më të shkurtër'
);
select is(
  pg_temp.rasti('owner Luan 3'), pg_temp.rasti('owner Luan 2'), 'Më shumë hapa nuk shtojnë asgjë'
);
select is(
  pg_temp.personat(pg_temp.rasti('owner Gjon 1')),
  'Zef-1+f Dile0 Gjon0 Prenda0 Arta1+p+f Luan1+f Ndue1',
  'Të dy partneret e Gjonit'
);
select is(
  pg_temp.personat(pg_temp.rasti('owner Dile 1')),
  'Zef-1+f Dile0 Gjon0+m Arta1+p+f Luan1+f Ndue1+p',
  'Partnerja tjetër e partnerit nuk ngarkohet vetë, por ka shenjë'
);
select is(
  (
    select count(*)::int
    from jsonb_array_elements(pg_temp.rasti('owner Kol 4') -> 'persons') as i
    where i ->> 'first_name' = 'Zef'
  ),
  1, 'Një paraardhës që arrihet nga dy degë shfaqet një herë'
);

-- 2. Lidhjet dhe bashkimet
select is(
  (
    select array[jsonb_array_length(t -> 'links'), jsonb_array_length(t -> 'unions')]
    from trungjet where rasti = 'owner Luan 3'
  ),
  array[10, 3], 'Gjithë trungu ka 10 lidhje dhe 3 bashkime'
);
select is_empty(
  $$
    select r.rasti, x
    from trungjet as r
    cross join lateral (
      select jsonb_array_elements(r.t -> 'links') as x, array['parent_id', 'child_id'] as skajet
      union all
      select jsonb_array_elements(r.t -> 'unions'), array['partner_a_id', 'partner_b_id']
    ) as l
    cross join unnest(l.skajet) as skaji
    where not r.t -> 'persons' @> jsonb_build_array(jsonb_build_object('id', x -> skaji))
  $$,
  'Çdo lidhje dhe bashkim ka të dy personat në të njëjtën përgjigje'
);
select is(
  (
    select array_agg(k order by k)
    from jsonb_object_keys(pg_temp.rasti('owner Luan 1') -> 'persons' -> 0) as k
  ),
  array[
    'are_parents_hidden', 'birth_year', 'death_year', 'first_name', 'gender', 'generation',
    'has_more_children', 'has_more_parents', 'has_more_partners', 'id', 'is_masked', 'last_name'
  ],
  'Karta e një personi ka vetëm këto fusha'
);

-- 3. Vlerat e hapave dhe një person pa të afërm
select is(
  pg_temp.rasti('owner Luan 0'), pg_temp.rasti('owner Luan 1'), 'Më pak se një hap vlen si një'
);
select is(
  (select t from trungjet where rasti = 'owner Luan'), pg_temp.rasti('owner Luan 3'),
  'Pa numër hapash merren tre'
);
select is(
  pg_temp.rasti('owner Luan 99'), pg_temp.rasti('owner Luan 3'), 'Një numër i madh nuk e prish'
);
select is(
  pg_temp.rasti('owner Vetja 3') - 'persons', '{"links": [], "unions": []}'::jsonb,
  'Pa të afërm kthehen lista bosh'
);
select is(pg_temp.personat(pg_temp.rasti('owner Vetja 3')), 'Vetja0', 'Dhe vetëm personi vetë');

-- 4. Kur nuk ka trung
select is(pg_temp.rasti('i huaj Luan 3'), null, 'I huaji nuk merr asgjë');
select is(pg_temp.rasti('owner Askush 3'), null, 'Personi që nuk ekziston');

-- 5. Maskimi: Koli është gjallë
select is(
  pg_temp.personat(pg_temp.rasti('viewer Luan 1')),
  pg_temp.personat(pg_temp.rasti('owner Luan 1')),
  'Pa kufizime, Viewer-i sheh të njëjtët persona si Owner-i'
);
select is(
  (
    select jsonb_agg(distinct jsonb_strip_nulls(l) - array['id', 'parent_id', 'child_id'])
    from jsonb_array_elements(pg_temp.rasti('viewer Kol 1') -> 'links') as l
    where l ->> 'child_id' = pg_temp.p('Kol')::text
  ),
  '[{"is_masked": true, "is_union_masked": true}]'::jsonb,
  'Lidhja e një të gjalli nuk tregon as llojin as versionin'
);

-- Mira, partnerja e Kolit, është edhe vajza e Zefit. Në të njëjtin hap Zefi arrihet si
-- gjyshi i Luanit (brezi -2) dhe si babai i Mirës (brezi 0).
savepoint mira;
insert into app.persons (id, tree_id, first_name, created_by, updated_by)
values (pg_temp.p('Mira'), :'a', 'Mira', :'agim', :'agim');
insert into app.unions (tree_id, partner_a_id, partner_b_id, created_by, updated_by)
values (:'a', least(pg_temp.p('Kol'), pg_temp.p('Mira')), greatest(pg_temp.p('Kol'), pg_temp.p('Mira')),
  :'agim', :'agim');
insert into app.parent_child (tree_id, parent_id, child_id, type, certainty, created_by, updated_by)
values (:'a', pg_temp.p('Zef'), pg_temp.p('Mira'), 'GENETIC', 'CONFIRMED', :'agim', :'agim');
set local role authenticated;
select pg_temp.trungu(1, 'Luan', 2) as me_miren \gset
reset role;
rollback to savepoint mira;
select is(
  pg_temp.personat(:'me_miren'::jsonb),
  'Pal-2 Dile-1 Gjon-1 Prenda-1 Vera-1 Arta0 Luan0 Ndue0 Zef0 Kol1 Mira1',
  'Kur dy degë japin breza të ndryshëm, merret ai më afër personit të zgjedhur'
);

-- 6. Luani është i kufizuar: për Viewer-in nuk ka prindër, as shenjë që ka
update app.persons set restricted_by_owner = true where id = pg_temp.p('Luan');
set local role authenticated;
insert into trungjet values
  ('viewer, kufizim', pg_temp.trungu(2, 'Luan', 1)),
  ('viewer, nga Gjoni', pg_temp.trungu(2, 'Gjon', 1)),
  ('owner, kufizim', pg_temp.trungu(1, 'Luan', 1));
reset role;
select is(
  pg_temp.personat(pg_temp.rasti('viewer, kufizim')), 'Vera-1+p Arta0 Luan0 Kol1',
  'Prindërit e një të kufizuari nuk kthehen dhe nuk ka shenjë për ta'
);
select is(
  pg_temp.personat(pg_temp.rasti('viewer, nga Gjoni')), 'Zef-1+f Dile0 Gjon0 Prenda0 Ndue1',
  'As nga prindi nuk duket se ka edhe një fëmijë'
);
select is(
  pg_temp.personat(pg_temp.rasti('owner, kufizim')), pg_temp.personat(pg_temp.rasti('owner Luan 1')),
  'Për Owner-in nuk ndryshon asgjë'
);

-- 7. Koshi
update app.persons set deleted_at = now(), delete_op_id = :'op' where id = pg_temp.p('Luan');
set local role authenticated;
select coalesce(pg_temp.trungu(1, 'Luan', 3)::text, 'bosh') as ne_kosh \gset
reset role;
select is(:'ne_kosh'::text, 'bosh', 'Një person në kosh nuk ka trung');

-- 8. Kufiri: Vetja merr 600 fëmijë
insert into app.persons (id, tree_id, first_name, created_by, updated_by)
select pg_temp.p('f' || nr), :'a', 'F', :'agim', :'agim' from generate_series(1, 600) as nr;
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
)
select :'a', pg_temp.p('Vetja'), pg_temp.p('f' || nr), 'GENETIC', 'CONFIRMED', :'agim', :'agim'
from generate_series(1, 600) as nr;

set local role authenticated;
insert into trungjet values ('kufiri', pg_temp.trungu(1, 'Vetja', 10));
reset role;
select is(
  jsonb_array_length(pg_temp.rasti('kufiri') -> 'persons'), 500, 'Më së shumti 500 persona'
);
select is(
  split_part(pg_temp.personat(pg_temp.rasti('kufiri')), ' ', 1), 'Vetja0+f',
  'Shenja tregon që ka ende fëmijë'
);

select * from finish();

rollback;
