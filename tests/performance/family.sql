-- Një trung sintetik për matjet (P-11): 10.000 persona dhe rreth 20.000 lidhje.
-- Vetëm për databazën lokale. Vlerat tree dhe owner i vendos performance.test.ts.
-- ID-ja e çdo personi del nga trungu dhe numri i tij, që matja ta dijë pa e lexuar.

begin;

-- 30 breza. Brezi 0 ka 401 persona, të tjerët 331.
create temp table person_plan as
select
  nr,
  md5(:'tree' || '-' || nr)::uuid as id,
  case when nr <= 401 then 0 else (nr - 402) / 331 + 1 end as brezi,
  case when nr <= 401 then nr - 1 else (nr - 402) % 331 end as vendi
from generate_series(1, 10000) as nr;

create unique index on person_plan (brezi, vendi);

-- Tre brezat e fundit janë të gjallë, brezi 29 i mitur. Rreth 3% janë të kufizuar.
insert into app.persons (
  id, tree_id, first_name, last_name, birth_last_name, father_name, llagap,
  gender, life_status, birth_year, birth_approximate, biography,
  restricted_by_owner, restricted_by_operator, created_by, updated_by
)
select
  id, :'tree',
  (array['Gjon', 'Dilë', 'Kolë', 'Marta', 'Ndue', 'Prenda', 'Lekë', 'Arta', 'Shkëlzen', 'Vera',
    'Luan', 'Mirë', 'Zef', 'Ajkunë', 'Pal', 'Drande'])[vendi % 2 + 1 + 2 * (nr * 7 % 8)],
  (array['Shehu', 'Marku', 'Çelaj', 'Müller', 'Kola', 'Gjergji', 'Deda', 'Përvizi', 'Hoxha',
    'Krasniqi', 'Bajraktari'])[nr * 5 % 11 + 1],
  case when vendi % 2 = 1 then (array['Gjoni', 'Leka', 'Çoku', 'Nikolli'])[nr % 4 + 1] end,
  (array['Pjetër', 'Gjergj', 'Mark'])[nr % 3 + 1],
  case when nr % 5 = 0 then (array['Kodra', 'Përroi', 'Guri'])[nr % 3 + 1] end,
  case when nr % 97 = 0 then 'UNKNOWN' when vendi % 2 = 0 then 'MALE' else 'FEMALE' end,
  case when brezi >= 27 then 'ALIVE' when nr % 41 = 0 then 'UNKNOWN' else 'DECEASED' end,
  extract(year from current_date)::int - 8 - (29 - brezi) * 27,
  brezi < 20,
  case when nr % 4 = 0 then rtrim(repeat('Jetoi dhe punoi në fshat. ', 20)) end,
  nr % 40 = 0, nr % 200 = 1,
  :'owner', :'owner'
from person_plan;

insert into app.person_name_variants (tree_id, person_id, name, created_by)
select :'tree', id, (array['Gjonë', 'Gjok', 'Dila', 'Nikë', 'Tone'])[nr % 5 + 1], :'owner'
from person_plan
where nr % 3 = 0;

-- Çdo çift: një burrë dhe gruaja pranë tij. 165 çifte për brez, 200 në brezin 0.
create temp table couple_plan as
select gen_random_uuid() as id, a.brezi, a.vendi / 2 as cifti, a.id as burri, b.id as gruaja
from person_plan as a
join person_plan as b on b.brezi = a.brezi and b.vendi = a.vendi + 1
where a.vendi % 2 = 0;

create unique index on couple_plan (brezi, cifti);

insert into app.unions (id, tree_id, partner_a_id, partner_b_id, type, created_by, updated_by)
select id, :'tree', least(burri, gruaja), greatest(burri, gruaja), 'MARRIAGE', :'owner', :'owner'
from couple_plan;

-- Çdo person nga brezi 1 ka dy prindër nga brezi i mëparshëm. Degët bashkohen shpejt,
-- sepse çdo brez ka vetëm 331 persona: i njëjti paraardhës arrihet nga shumë degë.
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, union_id, created_by, updated_by
)
select
  :'tree', v.prindi, p.id, 'GENETIC',
  case when p.nr % 23 = 0 then 'POSSIBLE' else 'CONFIRMED' end, c.id, :'owner', :'owner'
from person_plan as p
join couple_plan as c on c.brezi = p.brezi - 1 and c.cifti = (p.vendi * 37 + p.brezi) % 165
cross join lateral (values (c.burri), (c.gruaja)) as v (prindi);

-- Çdo i 12-ti ka edhe një prind birësues, dhe gjysma e tyre edhe një thjeshtër
insert into app.parent_child (
  tree_id, parent_id, child_id, type, certainty, created_by, updated_by
)
select :'tree', v.prindi, p.id, v.lloji, 'CONFIRMED', :'owner', :'owner'
from person_plan as p
join couple_plan as c on c.brezi = p.brezi - 1 and c.cifti = (p.vendi * 37 + p.brezi + 80) % 165
cross join lateral (values (c.burri, 'ADOPTIVE', 12), (c.gruaja, 'STEP', 24)) as v (prindi, lloji, hapi)
where p.nr % v.hapi = 0;

commit;

analyze app.persons, app.person_name_variants, app.unions, app.parent_child;
