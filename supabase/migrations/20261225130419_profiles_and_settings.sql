-- Profilet e përdoruesve dhe kufijtë e aplikacionit (A-18, FR-01, FR-03, FR-50, P-09).

-- 1. Profilet. Rreshti krijohet vetëm kur përdoruesi e plotëson profilin.
-- "on delete restrict": një llogari me profil nuk fshihet drejtpërdrejt te Auth.
create table app.profiles (
  user_id uuid primary key references auth.users (id) on delete restrict,
  display_name text not null,
  language text not null,
  age_confirmed_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint profiles_display_name_check check (
    char_length(display_name) between 1 and 80
    and display_name !~ '^\s|\s$'
  ),

  constraint profiles_language_check
    check (language in ('sq', 'de', 'en'))
);

alter table app.profiles owner to app_owner;
alter table app.profiles enable row level security;

-- Përdoruesi lexon vetëm profilin e vet
create policy profiles_select_own on app.profiles
  for select
  to authenticated
  using (user_id = (select auth.uid()));

-- age_confirmed_at nuk jepet, sepse asnjë lexim nuk ka nevojë për të
grant usage on schema app to authenticated;
grant select (user_id, display_name, language) on app.profiles to authenticated;

-- 2. Kufijtë e aplikacionit. RLS pa asnjë politikë: i lexojnë vetëm
-- funksionet që i zotëron app_owner.
create table app.settings (
  key text primary key,
  value integer not null,
  updated_at timestamptz not null default now(),

  constraint settings_value_check check (value >= 0)
);

alter table app.settings owner to app_owner;
alter table app.settings enable row level security;

-- P-09: në sa trunge mund të jetë Owner një përdorues
insert into app.settings (key, value) values ('max_owned_trees', 3);
