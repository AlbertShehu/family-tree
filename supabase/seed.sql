-- Të dhëna sintetike për zhvillimin lokal dhe CI (NFR-14). Asnjë e dhënë reale.
--
-- KUJDES: llogaritë këtu kanë një fjalëkalim publik. Ky skedar ekzekutohet vetëm
-- në databazën lokale. Mos përdor kurrë "supabase db push --include-seed".
--
--   Llogaria           Familja Prove   Familja e Besës
--   agim@example.test  Owner           nuk e sheh
--   besa@example.test  Owner           Owner
--   cena@example.test  Viewer          nuk e sheh
--
-- Fjalëkalimi për të tre: vetem-lokalisht

-- 1. Llogaritë te Auth, me email të verifikuar
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
)
select
  '00000000-0000-0000-0000-000000000000', u.id::uuid, 'authenticated', 'authenticated',
  u.email, extensions.crypt('vetem-lokalisht', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}', '{}', now(), now(),
  '', '', '', ''
from (
  values
    ('10000000-0000-0000-0000-000000000001', 'agim@example.test'),
    ('10000000-0000-0000-0000-000000000002', 'besa@example.test'),
    ('10000000-0000-0000-0000-000000000003', 'cena@example.test')
) as u (id, email);

insert into auth.identities (
  provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at
)
select
  u.id::text, u.id,
  jsonb_build_object('sub', u.id, 'email', u.email, 'email_verified', true),
  'email', now(), now(), now()
from auth.users as u
where u.email in ('agim@example.test', 'besa@example.test', 'cena@example.test');

-- 2. Profilet
insert into app.profiles (user_id, display_name, language, age_confirmed_at) values
  ('10000000-0000-0000-0000-000000000001', 'Agim', 'sq', now()),
  ('10000000-0000-0000-0000-000000000002', 'Besa', 'de', now()),
  ('10000000-0000-0000-0000-000000000003', 'Cena', 'en', now());

-- 3. Trungjet dhe anëtarët
insert into app.trees (id, name, created_by, updated_by) values
  ('10000000-0000-0000-0000-0000000000aa', 'Familja Prove',
   '10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001'),
  ('10000000-0000-0000-0000-0000000000bb', 'Familja e Besës',
   '10000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002');

insert into app.memberships (tree_id, user_id, role) values
  ('10000000-0000-0000-0000-0000000000aa', '10000000-0000-0000-0000-000000000001', 'OWNER'),
  ('10000000-0000-0000-0000-0000000000aa', '10000000-0000-0000-0000-000000000002', 'OWNER'),
  ('10000000-0000-0000-0000-0000000000aa', '10000000-0000-0000-0000-000000000003', 'VIEWER'),
  ('10000000-0000-0000-0000-0000000000bb', '10000000-0000-0000-0000-000000000002', 'OWNER');

-- 4. Familja Prove, me rastet që duhen provuar në faqe. Krijohet me funksionet e api, si
-- Agimi, prandaj kalon nga të njëjtat kontrolle dhe ka historik si në përdorimin e vërtetë.
-- Vitet e të rinjve llogariten nga viti i sotëm, që i mituri të mbetet i mitur.
do $$
declare
  tree constant uuid := '10000000-0000-0000-0000-0000000000aa';
  this_year constant integer := extract(year from current_date);
  ids jsonb := '{}';
  union_ids jsonb := '{}';
  person app.persons;
  item record;
begin
  perform set_config(
    'request.jwt.claims', '{"sub": "10000000-0000-0000-0000-000000000001"}', true
  );
  set local role authenticated;

  for item in
    select v.key, v.variants, v.fields
    from (values
      -- Brezat e vjetër: data të pjesshme dhe të përafërta, variante, llagap
      ('nik', '{}'::text[], jsonb_build_object(
        'first_name', 'Nik', 'last_name', 'Kodra', 'gender', 'MALE',
        'birth_year', 1870, 'birth_approximate', true,
        'notes', 'Statusi nuk dihet, por ka lindur para më shumë se 110 vjetësh.')),
      ('hasan', '{Hasani,Asan}', jsonb_build_object(
        'first_name', 'Hasan', 'last_name', 'Prova', 'father_name', 'Sinan', 'llagap', 'Guri',
        'gender', 'MALE', 'life_status', 'DECEASED',
        'birth_year', 1898, 'birth_approximate', true, 'birth_place', 'Fshati i Sipërm',
        'death_year', 1971, 'death_month', 3,
        'biography', 'Hasani ishte gurgdhendës. Ndërtoi shtëpinë e parë të familjes.',
        'personal_history', 'U zhvendos në Fshatin e Poshtëm rreth vitit 1920.',
        'notes', 'Viti i lindjes është nga kujtesa e familjes.')),
      ('hava', '{}', jsonb_build_object(
        'first_name', 'Hava', 'last_name', 'Prova', 'birth_last_name', 'Kodra',
        'gender', 'FEMALE', 'life_status', 'DECEASED', 'birth_year', 1902, 'death_year', 1980)),
      ('kol', '{}', jsonb_build_object(
        'first_name', 'Kol', 'last_name', 'Prova', 'gender', 'MALE', 'life_status', 'DECEASED',
        'birth_year', 1895, 'death_year', 1960,
        'notes', 'Data nuk përputhet: del më i vjetër se babai.')),
      -- Vetëm me mbiemër
      ('pa emër', '{}', jsonb_build_object(
        'last_name', 'Prova', 'life_status', 'DECEASED', 'birth_year', 1924, 'death_year', 1924)),
      ('sabri', '{}', jsonb_build_object(
        'first_name', 'Sabri', 'last_name', 'Prova', 'father_name', 'Hasan', 'gender', 'MALE',
        'life_status', 'DECEASED', 'birth_year', 1926, 'birth_month', 5, 'birth_day', 14,
        'death_year', 1999, 'death_month', 11, 'death_day', 2)),
      ('nexhmije', '{}', jsonb_build_object(
        'first_name', 'Nexhmije', 'last_name', 'Prova', 'birth_last_name', 'Çela',
        'gender', 'FEMALE', 'life_status', 'DECEASED', 'birth_year', 1929, 'death_year', 2004)),
      ('zana', '{}', jsonb_build_object(
        'first_name', 'Zana', 'last_name', 'Dhima', 'birth_last_name', 'Prova',
        'gender', 'FEMALE', 'life_status', 'DECEASED', 'birth_year', 1931, 'death_year', 2010)),
      ('luan', '{}', jsonb_build_object(
        'first_name', 'Luan', 'last_name', 'Dhima', 'gender', 'MALE', 'life_status', 'DECEASED',
        'birth_year', 1928, 'death_year', 1995)),
      -- Dy martesa: Drita dhe Vjosa
      ('agron', '{}', jsonb_build_object(
        'first_name', 'Agron', 'last_name', 'Prova', 'father_name', 'Sabri', 'gender', 'MALE',
        'life_status', 'DECEASED', 'birth_year', 1952, 'death_year', 2015)),
      ('drita', '{}', jsonb_build_object(
        'first_name', 'Drita', 'last_name', 'Prova', 'gender', 'FEMALE',
        'life_status', 'DECEASED', 'birth_year', 1954, 'death_year', 1981)),
      ('vjosa', '{}', jsonb_build_object(
        'first_name', 'Vjosa', 'last_name', 'Prova', 'birth_last_name', 'Marku',
        'gender', 'FEMALE', 'life_status', 'ALIVE', 'birth_year', 1962)),
      ('fatime', '{}', jsonb_build_object(
        'first_name', 'Fatime', 'last_name', 'Prova', 'gender', 'FEMALE',
        'life_status', 'ALIVE', 'birth_year', 1955, 'birth_month', 8)),
      ('petrit', '{}', jsonb_build_object(
        'first_name', 'Petrit', 'last_name', 'Leka', 'gender', 'MALE',
        'life_status', 'UNKNOWN', 'birth_year', 1950)),
      ('lule', '{}', jsonb_build_object(
        'first_name', 'Lule', 'last_name', 'Berisha', 'birth_last_name', 'Dhima',
        'gender', 'FEMALE', 'life_status', 'UNKNOWN', 'birth_year', 1956)),
      -- Të rritur të gjallë
      ('arben', '{}', jsonb_build_object(
        'first_name', 'Arben', 'last_name', 'Prova', 'father_name', 'Agron', 'llagap', 'Guri',
        'gender', 'MALE', 'life_status', 'ALIVE', 'birth_year', 1976, 'birth_month', 2,
        'birth_day', 9, 'birth_place', 'Qyteti i Provës')),
      ('elira', '{}', jsonb_build_object(
        'first_name', 'Elira', 'last_name', 'Prova', 'gender', 'FEMALE',
        'life_status', 'ALIVE', 'birth_year', 1979)),
      ('gent', '{}', jsonb_build_object(
        'first_name', 'Gent', 'last_name', 'Prova', 'gender', 'MALE',
        'life_status', 'ALIVE', 'birth_year', 1988)),
      ('albana', '{}', jsonb_build_object(
        'first_name', 'Albana', 'last_name', 'Prova', 'gender', 'FEMALE',
        'life_status', 'ALIVE', 'birth_year', 1991)),
      ('mira', '{}', jsonb_build_object(
        'first_name', 'Mira', 'last_name', 'Prova', 'birth_last_name', 'Berisha',
        'gender', 'FEMALE', 'life_status', 'ALIVE', 'birth_year', 1981)),
      ('valbona', '{}', jsonb_build_object(
        'first_name', 'Valbona', 'last_name', 'Berisha', 'gender', 'FEMALE',
        'life_status', 'ALIVE', 'birth_year', 1984)),
      ('nora', '{}', jsonb_build_object(
        'first_name', 'Nora', 'last_name', 'Marku', 'gender', 'OTHER',
        'life_status', 'ALIVE', 'birth_year', 1983)),
      -- Të mitur, dhe mosha që nuk dihet me siguri
      ('era', '{}', jsonb_build_object(
        'first_name', 'Era', 'last_name', 'Prova', 'gender', 'FEMALE',
        'life_status', 'ALIVE', 'birth_year', this_year - 14)),
      ('dion', '{}', jsonb_build_object(
        'first_name', 'Dion', 'last_name', 'Prova', 'gender', 'MALE',
        'life_status', 'ALIVE', 'birth_year', this_year - 9)),
      -- I njëjti emër si stërgjyshi. Me vetëm vitin, 18 vjet nuk janë të sigurta.
      ('hasan i ri', '{}', jsonb_build_object(
        'first_name', 'Hasan', 'last_name', 'Prova', 'gender', 'MALE',
        'life_status', 'ALIVE', 'birth_year', this_year - 18)),
      ('teuta', '{}', jsonb_build_object(
        'first_name', 'Teuta', 'last_name', 'Berisha', 'life_status', 'ALIVE')),
      -- Pa asnjë lidhje
      ('tomë', '{}', jsonb_build_object('first_name', 'Tomë')),
      -- Përfundon në kosh
      ('gabim', '{}', jsonb_build_object('first_name', 'Gabim', 'last_name', 'Prova'))
    ) as v (key, variants, fields)
  loop
    person := jsonb_populate_record(null::app.persons, item.fields);
    ids := ids || jsonb_build_object(item.key, api.create_person(
      tree, person.first_name, person.last_name, person.birth_last_name, person.father_name,
      person.llagap, item.variants,
      coalesce(person.gender, 'UNKNOWN'), coalesce(person.life_status, 'UNKNOWN'),
      person.birth_year, person.birth_month, person.birth_day,
      coalesce(person.birth_approximate, false), person.birth_place,
      person.death_year, person.death_month, person.death_day,
      coalesce(person.death_approximate, false),
      person.biography, person.personal_history, person.notes
    ));
  end loop;

  for item in
    select v.partner_1, v.partner_2, v.type
    from (values
      ('hasan', 'hava', 'MARRIAGE'),
      ('sabri', 'nexhmije', 'MARRIAGE'),
      ('luan', 'zana', 'MARRIAGE'),
      ('agron', 'drita', 'MARRIAGE'),
      ('agron', 'vjosa', 'MARRIAGE'),
      ('petrit', 'fatime', 'PARTNERSHIP'),
      ('arben', 'mira', 'MARRIAGE'),
      ('elira', 'nora', 'UNKNOWN')
    ) as v (partner_1, partner_2, type)
  loop
    union_ids := union_ids || jsonb_build_object(
      item.partner_1 || '+' || item.partner_2,
      api.create_union(
        tree, (ids ->> item.partner_1)::uuid, (ids ->> item.partner_2)::uuid, item.type
      )
    );
  end loop;

  for item in
    select v.parent, v.child, v.type, v.certainty, v.union_key
    from (values
      ('nik', 'hava', 'GENETIC', 'POSSIBLE', null),
      ('hasan', 'kol', 'GENETIC', 'CONTESTED', null),
      ('hasan', 'pa emër', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('hava', 'pa emër', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('hasan', 'sabri', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('hava', 'sabri', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('hasan', 'zana', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('hava', 'zana', 'GENETIC', 'CONFIRMED', 'hasan+hava'),
      ('sabri', 'agron', 'GENETIC', 'CONFIRMED', 'sabri+nexhmije'),
      ('nexhmije', 'agron', 'GENETIC', 'CONFIRMED', 'sabri+nexhmije'),
      ('sabri', 'fatime', 'GENETIC', 'CONFIRMED', 'sabri+nexhmije'),
      ('nexhmije', 'fatime', 'GENETIC', 'CONFIRMED', 'sabri+nexhmije'),
      ('luan', 'lule', 'GENETIC', 'CONFIRMED', 'luan+zana'),
      ('zana', 'lule', 'GENETIC', 'CONFIRMED', 'luan+zana'),
      ('agron', 'arben', 'GENETIC', 'CONFIRMED', 'agron+drita'),
      ('drita', 'arben', 'GENETIC', 'CONFIRMED', 'agron+drita'),
      ('agron', 'elira', 'GENETIC', 'CONFIRMED', 'agron+drita'),
      ('drita', 'elira', 'GENETIC', 'CONFIRMED', 'agron+drita'),
      ('vjosa', 'elira', 'STEP', 'CONFIRMED', null),
      ('agron', 'gent', 'GENETIC', 'CONFIRMED', 'agron+vjosa'),
      ('vjosa', 'gent', 'GENETIC', 'CONFIRMED', 'agron+vjosa'),
      -- Albana ka katër prindër: dy biologjikë dhe dy adoptues
      ('fatime', 'albana', 'GENETIC', 'CONFIRMED', 'petrit+fatime'),
      ('petrit', 'albana', 'GENETIC', 'POSSIBLE', 'petrit+fatime'),
      ('agron', 'albana', 'ADOPTIVE', 'CONFIRMED', 'agron+vjosa'),
      ('vjosa', 'albana', 'ADOPTIVE', 'CONFIRMED', 'agron+vjosa'),
      ('lule', 'mira', 'GENETIC', 'CONFIRMED', null),
      ('lule', 'valbona', 'GENETIC', 'CONFIRMED', null),
      ('lule', 'teuta', 'GENETIC', 'CONFIRMED', null),
      -- Fëmijët e Arbenit dhe Mirës e kanë Hasanin paraardhës nga dy degë.
      -- Era është e mitur dhe ka tre prindër.
      ('arben', 'era', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('mira', 'era', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('nora', 'era', 'GESTATIONAL', 'CONFIRMED', null),
      ('arben', 'dion', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('mira', 'dion', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('arben', 'hasan i ri', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('mira', 'hasan i ri', 'GENETIC', 'CONFIRMED', 'arben+mira'),
      ('hasan', 'gabim', 'GENETIC', 'CONFIRMED', null)
    ) as v (parent, child, type, certainty, union_key)
  loop
    perform api.link_parent(
      tree, (ids ->> item.parent)::uuid, (ids ->> item.child)::uuid,
      item.type, item.certainty, (union_ids ->> item.union_key)::uuid
    );
  end loop;

  -- Një person në kosh, bashkë me lidhjen e tij
  perform api.delete_person(tree, (ids ->> 'gabim')::uuid, 1, 1);

  -- Besa, Owner-i tjetër, kufizon Gentin
  perform set_config(
    'request.jwt.claims', '{"sub": "10000000-0000-0000-0000-000000000002"}', true
  );
  perform api.set_restricted(tree, (ids ->> 'gent')::uuid, true);

  -- Kufizimi nga operatori nuk ka funksion në api, prandaj vendoset drejtpërdrejt
  reset role;
  perform set_config('request.jwt.claims', '', true);
  update app.persons set restricted_by_operator = true where id = (ids ->> 'valbona')::uuid;
end;
$$;
