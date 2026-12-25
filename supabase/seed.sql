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
