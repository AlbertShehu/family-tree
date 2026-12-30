begin;

create extension if not exists pgtap with schema extensions;

select plan(23);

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

-- Linja: Bardh, Anton (gjini e panjohur), Zef, Gjon, Luan, Ndue. Gjoni ka edhe një baba
-- birësues (Mark) dhe një njerk (Prek). Luani ka edhe një baba birësues (Pjetër, vëllai i
-- Gjonit) dhe një të mundshëm (Gjergj). Koli është gjallë, dhe Toma është njerku i tij.
insert into app.persons (
  id, tree_id, first_name, gender, life_status, birth_year, created_by, updated_by
)
select pg_temp.p(emri), :'a', emri, gjinia, case when emri = 'Kol' then 'ALIVE' else 'DECEASED' end, 1950,
  :'agim', :'agim'
from (values
  ('Bardh', 'MALE'), ('Anton', 'UNKNOWN'), ('Zef', 'MALE'), ('Dile', 'FEMALE'), ('Gjon', 'MALE'),
  ('Marta', 'FEMALE'), ('Luan', 'MALE'), ('Arta', 'FEMALE'), ('Kol', 'MALE'), ('Ndue', 'MALE'),
  ('Pal', 'MALE'), ('Mark', 'MALE'), ('Prek', 'MALE'), ('Pjetër', 'MALE'), ('Gjergj', 'MALE'),
  ('Toma', 'MALE')
) as v (emri, gjinia);

insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
)
select :'a', pg_temp.p(prindi), pg_temp.p(femija), lloji, siguria, :'agim', :'agim'
from (values
  ('Bardh',  'Anton',  'GENETIC',  'CONFIRMED'), ('Anton', 'Zef',  'GENETIC',  'CONFIRMED'),
  ('Zef',    'Gjon',   'GENETIC',  'CONFIRMED'), ('Dile',  'Gjon', 'GENETIC',  'CONFIRMED'),
  ('Zef',    'Pjetër', 'GENETIC',  'CONFIRMED'), ('Mark',  'Gjon', 'ADOPTIVE', 'CONFIRMED'),
  ('Prek',   'Gjon',   'STEP',     'CONFIRMED'), ('Gjon',  'Luan', 'GENETIC',  'CONFIRMED'),
  ('Marta',  'Luan',   'GENETIC',  'CONFIRMED'), ('Pjetër', 'Luan', 'ADOPTIVE', 'CONFIRMED'),
  ('Gjergj', 'Luan',   'GENETIC',  'POSSIBLE'),  ('Gjon',  'Arta', 'GENETIC',  'CONFIRMED'),
  ('Marta',  'Arta',   'GENETIC',  'CONFIRMED'), ('Gjon',  'Kol',  'GENETIC',  'CONFIRMED'),
  ('Toma',   'Kol',    'STEP',     'CONFIRMED'), ('Luan',  'Ndue', 'GENETIC',  'CONFIRMED'),
  ('Arta',   'Pal',    'GENETIC',  'CONFIRMED')
) as v (prindi, femija, lloji, siguria);

-- Filtrat që mungojnë marrin vlerat fillestare të funksionit
create function pg_temp.linja(
  p_nr integer, p_emri text, p_line text, p_generations integer default 10,
  p_te_tjerat boolean default false, p_gjithe_lidhjet boolean default false
)
returns jsonb
language plpgsql
as $$
declare
  trungu constant uuid := '00000000-0000-0000-0000-0000000000aa';
begin
  perform set_config(
    'request.jwt.claims',
    format('{"sub": "00000000-0000-0000-0000-00000000000%s"}', p_nr), true
  );
  if p_gjithe_lidhjet then
    return api.get_line(
      trungu, pg_temp.p(p_emri), p_line, p_generations,
      array['GENETIC', 'GESTATIONAL', 'ADOPTIVE', 'STEP'],
      array['CONFIRMED', 'POSSIBLE', 'CONTESTED'], p_te_tjerat
    );
  end if;
  return api.get_line(
    trungu, pg_temp.p(p_emri), p_line, p_generations, p_include_other_genders => p_te_tjerat
  );
end;
$$;

-- Çdo person: emri, brezi, / kur linja nuk vazhdon përmes tij, +p dhe +f kur ka ende
create function pg_temp.personat(p_linja jsonb)
returns text
language sql
as $$
  select string_agg(
    concat(
      i ->> 'first_name', i ->> 'generation',
      case when not (i -> 'carries_line')::boolean then '/' end,
      case when (i -> 'has_more_parents')::boolean then '+p' end,
      case when (i -> 'has_more_children')::boolean then '+f' end
    ),
    ' ' order by nr
  )
  from jsonb_array_elements(p_linja -> 'persons') with ordinality as v (i, nr);
$$;

create temp table linjat (rasti text, l jsonb);
grant insert on linjat to authenticated;
grant execute on function
  pg_temp.p(text), pg_temp.linja(integer, text, text, integer, boolean, boolean)
to authenticated;

set local role authenticated;
insert into linjat values
  ('luan', pg_temp.linja(1, 'Luan', 'MALE')),
  ('gjon', pg_temp.linja(1, 'Gjon', 'MALE')),
  ('gjon femërore', pg_temp.linja(1, 'Gjon', 'FEMALE')),
  ('arta', pg_temp.linja(1, 'Arta', 'MALE')),
  ('marta', pg_temp.linja(1, 'Marta', 'FEMALE')),
  ('gjon, të tjerat', pg_temp.linja(1, 'Gjon', 'MALE', 10, true)),
  ('luan, gjithë lidhjet', pg_temp.linja(1, 'Luan', 'MALE', 10, false, true)),
  ('gjon 1', pg_temp.linja(1, 'Gjon', 'MALE', 1, true)),
  ('gjon 0', pg_temp.linja(1, 'Gjon', 'MALE', 0, true)),
  ('gjon null', pg_temp.linja(1, 'Gjon', 'MALE', null)),
  ('viewer gjon', pg_temp.linja(2, 'Gjon', 'MALE')),
  ('owner toma', pg_temp.linja(1, 'Toma', 'MALE')),
  ('viewer toma', pg_temp.linja(2, 'Toma', 'MALE')),
  ('i huaj', pg_temp.linja(3, 'Gjon', 'MALE')),
  ('linjë tjetër', pg_temp.linja(1, 'Gjon', 'OTHER')),
  ('pa linjë', pg_temp.linja(1, 'Gjon', null));
reset role;

create function pg_temp.rasti(p_rasti text)
returns jsonb
language sql
as $$ select l from linjat where rasti = p_rasti $$;

-- 1. Kush është në linjë (FR-31)
select is(
  pg_temp.personat(pg_temp.rasti('luan')),
  'Mark-2 Zef-2 Gjon-1 Pjetër-1 Luan0 Ndue1',
  'Disa baballarë japin disa degë, dhe Zefi shfaqet një herë'
);
select is(
  jsonb_array_length(pg_temp.rasti('luan') -> 'links'), 6, 'Të dyja degët deri te Zefi kanë lidhje'
);
select is(
  pg_temp.personat(pg_temp.rasti('gjon')),
  'Mark-1 Zef-1 Gjon0 Arta1/ Kol1 Luan1 Ndue2',
  'Vajza shfaqet, por linja nuk vazhdon te djali i saj'
);
select is(
  pg_temp.personat(pg_temp.rasti('gjon femërore')), 'Dile-1 Gjon0/',
  'Linja femërore e një burri shkon vetëm lart'
);
select is(
  pg_temp.personat(pg_temp.rasti('arta')), 'Mark-2 Zef-2 Gjon-1 Arta0/',
  'Një vajzë e sheh linjën e babait'
);
select is(
  pg_temp.personat(pg_temp.rasti('marta')), 'Marta0 Arta1 Luan1/ Pal2/',
  'Linja femërore poshtë'
);

-- 2. Filtrat
select is(
  pg_temp.personat(pg_temp.rasti('gjon, të tjerat')),
  'Bardh-3 Anton-2 Mark-1 Zef-1 Gjon0 Arta1/ Kol1 Luan1 Ndue2',
  'Gjinia e panjohur përfshihet vetëm me filtër, dhe linja vazhdon përmes saj'
);
select is(
  pg_temp.personat(pg_temp.rasti('luan, gjithë lidhjet')),
  'Mark-2 Prek-2 Zef-2 Gjergj-1 Gjon-1 Pjetër-1 Luan0 Ndue1',
  'Njerku dhe babai i mundshëm vijnë vetëm me filtrat e tyre'
);

-- 3. Numri i brezave
select is(
  pg_temp.personat(pg_temp.rasti('gjon 1')), 'Mark-1 Zef-1+p Gjon0 Arta1/ Kol1 Luan1+f',
  'Me një brez, shenjat tregojnë ku linja vazhdon'
);
select is(pg_temp.rasti('gjon 0'), pg_temp.rasti('gjon 1'), 'Më pak se një brez vlen si një');
select is(pg_temp.rasti('gjon null'), pg_temp.rasti('gjon'), 'Pa numër merren 10 breza');

-- 4. Kur nuk ka linjë
select is(pg_temp.rasti('i huaj'), null, 'I huaji nuk merr asgjë');
select is(pg_temp.rasti('linjë tjetër'), null, 'Ka vetëm dy linja');
select is(pg_temp.rasti('pa linjë'), null, 'Linja është e detyrueshme');

-- 5. Një lidhje e maskuar nuk e tregon llojin përmes filtrit
select is(pg_temp.personat(pg_temp.rasti('owner toma')), 'Toma0', 'Për Owner-in STEP nuk kalon filtrin');
select is(
  pg_temp.personat(pg_temp.rasti('viewer toma')), 'Toma0 Kol1',
  'Viewer-i e sheh Kolin si fëmijë, si te trungu'
);
select is(
  (
    select jsonb_agg(jsonb_strip_nulls(l) - array['id', 'parent_id', 'child_id'])
    from jsonb_array_elements(pg_temp.rasti('viewer toma') -> 'links') as l
  ),
  '[{"is_masked": true, "is_union_masked": true}]'::jsonb, 'Por lidhja nuk ka lloj'
);
select is(
  pg_temp.personat(pg_temp.rasti('viewer gjon')), pg_temp.personat(pg_temp.rasti('gjon')),
  'Koli gjenetik te Gjoni duket njësoj'
);

-- Arta bëhet edhe nëna e Ndueut, që është tashmë në linjë përmes Luanit
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
) values (:'a', pg_temp.p('Arta'), pg_temp.p('Ndue'), 'GENETIC', 'CONFIRMED', :'agim', :'agim');
set local role authenticated;
insert into linjat values ('arta dhe ndue', pg_temp.linja(1, 'Gjon', 'MALE'));
reset role;
select is(
  jsonb_array_length(pg_temp.rasti('arta dhe ndue') -> 'links'), 6,
  'Lidhja përmes një vajze nuk është pjesë e linjës mashkullore'
);

-- 6. Gjoni është i kufizuar: gjinia dhe prindërit e tij janë të fshehur për Viewer-in
update app.persons set restricted_by_owner = true where id = pg_temp.p('Gjon');
set local role authenticated;
insert into linjat values
  ('kufizim', pg_temp.linja(2, 'Luan', 'MALE')),
  ('kufizim, të tjerat', pg_temp.linja(2, 'Luan', 'MALE', 10, true));
reset role;
select is(
  pg_temp.personat(pg_temp.rasti('kufizim')), 'Zef-2 Pjetër-1 Luan0 Ndue1',
  'Një gjini e fshehur trajtohet si e panjohur'
);
select is(
  pg_temp.personat(pg_temp.rasti('kufizim, të tjerat')),
  'Bardh-4 Anton-3 Zef-2 Gjon-1 Pjetër-1 Luan0 Ndue1',
  'Me filtër shfaqet edhe ai, por pa babain birësues'
);

-- 7. Kufiri: Toma merr 600 djem
insert into app.persons (id, tree_id, first_name, gender, life_status, created_by, updated_by)
select pg_temp.p('f' || nr), :'a', 'F', 'MALE', 'DECEASED', :'agim', :'agim'
from generate_series(1, 600) as nr;
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
)
select :'a', pg_temp.p('Toma'), pg_temp.p('f' || nr), 'GENETIC', 'CONFIRMED', :'agim', :'agim'
from generate_series(1, 600) as nr;

set local role authenticated;
insert into linjat values ('kufiri', pg_temp.linja(1, 'Toma', 'MALE'));
reset role;
select is(
  jsonb_array_length(pg_temp.rasti('kufiri') -> 'persons'), 500, 'Më së shumti 500 persona'
);
select is(
  split_part(pg_temp.personat(pg_temp.rasti('kufiri')), ' ', 1), 'Toma0+f',
  'Shenja tregon që ka ende fëmijë'
);

select * from finish();

rollback;
