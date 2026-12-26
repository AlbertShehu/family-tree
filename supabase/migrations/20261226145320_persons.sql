-- Personat dhe operacionet e fshirjes (A-06, A-10, A-11, A-14, FR-10 deri FR-19).
-- RLS aktivizohet pa asnjë politikë dhe pa asnjë grant: deri te hapi 2,
-- këto tabela i lexojnë vetëm funksionet që i zotëron app_owner.

-- 1. Ndihmësit

-- Një datë e pjesshme: vetëm viti, viti dhe muaji, ose e plotë (FR-12).
-- "E përafërt" vlen vetëm për vitin.
create function app.is_partial_date(
  p_year integer,
  p_month integer,
  p_day integer,
  p_approximate boolean
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_year is null then
      p_month is null and p_day is null and not p_approximate
    when p_year not between 1 and 9999 then false
    when p_month is null then p_day is null
    when p_approximate then false
    when p_month not between 1 and 12 then false
    when p_day is null then true
    -- Dita e fundit e muajit, që 31 shkurti të refuzohet
    else p_day between 1 and extract(
      day from make_date(p_year, p_month, 1) + interval '1 month' - interval '1 day'
    )
  end;
$$;

-- Versioni për optimistic locking (A-10). E rrit databaza në çdo ndryshim,
-- prandaj asnjë funksion nuk mund ta harrojë ose ta vendosë vetë.
create function app.bump_version()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.version := old.version + 1;
  new.updated_at := now();
  return new;
end;
$$;

alter function app.is_partial_date(integer, integer, integer, boolean) owner to app_owner;
alter function app.bump_version() owner to app_owner;

-- 2. Operacionet e fshirjes: një rresht për çdo veprim, që gjithçka
-- e fshirë bashkë të rikthehet bashkë.
-- actor_user_id nuk ka çelës të huaj, si te app.trees.
create table app.delete_operations (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null references app.trees (id) on delete restrict,
  actor_user_id uuid not null,
  created_at timestamptz not null default now(),
  restored_at timestamptz,
  purged_at timestamptz,

  -- Për çelësat e huaj të përbërë (AR-03)
  constraint delete_operations_tree_id_key unique (tree_id, id)
);

alter table app.delete_operations owner to app_owner;
alter table app.delete_operations enable row level security;

-- 3. Personat
create table app.persons (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null references app.trees (id) on delete restrict,

  -- Emrat. Për personat historikë, last_name është mbiemri i fundit i njohur.
  first_name text,
  last_name text,
  birth_last_name text,
  father_name text,
  llagap text,

  gender text not null default 'UNKNOWN',
  life_status text not null default 'UNKNOWN',

  birth_year integer,
  birth_month integer,
  birth_day integer,
  birth_approximate boolean not null default false,
  birth_place text,

  death_year integer,
  death_month integer,
  death_day integer,
  death_approximate boolean not null default false,

  biography text,
  personal_history text,
  notes text,

  -- Statusi "I kufizuar", me dy burime të ndara (A-14)
  restricted_by_owner boolean not null default false,
  restricted_by_operator boolean not null default false,

  deleted_at timestamptz,
  delete_op_id uuid,

  version integer not null default 1,
  created_by uuid not null,
  updated_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint persons_tree_id_key unique (tree_id, id),

  constraint persons_delete_operation_fkey
    foreign key (tree_id, delete_op_id)
    references app.delete_operations (tree_id, id) on delete restrict,

  -- Viewer-i sheh vetëm këta dy emra, prandaj njëri duhet të ekzistojë
  constraint persons_name_required_check
    check (first_name is not null or last_name is not null),

  constraint persons_first_name_check check (
    char_length(first_name) between 1 and 100
    and first_name !~ '^\s|\s$'
  ),

  constraint persons_last_name_check check (
    char_length(last_name) between 1 and 100
    and last_name !~ '^\s|\s$'
  ),

  constraint persons_birth_last_name_check check (
    char_length(birth_last_name) between 1 and 100
    and birth_last_name !~ '^\s|\s$'
  ),

  constraint persons_father_name_check check (
    char_length(father_name) between 1 and 100
    and father_name !~ '^\s|\s$'
  ),

  constraint persons_llagap_check check (
    char_length(llagap) between 1 and 100
    and llagap !~ '^\s|\s$'
  ),

  constraint persons_birth_place_check check (
    char_length(birth_place) between 1 and 200
    and birth_place !~ '^\s|\s$'
  ),

  constraint persons_biography_check check (
    char_length(biography) between 1 and 10000
    and biography !~ '^\s|\s$'
  ),

  constraint persons_personal_history_check check (
    char_length(personal_history) between 1 and 10000
    and personal_history !~ '^\s|\s$'
  ),

  constraint persons_notes_check check (
    char_length(notes) between 1 and 10000
    and notes !~ '^\s|\s$'
  ),

  constraint persons_gender_check
    check (gender in ('MALE', 'FEMALE', 'OTHER', 'UNKNOWN')),

  constraint persons_life_status_check
    check (life_status in ('ALIVE', 'DECEASED', 'UNKNOWN')),

  constraint persons_birth_date_check
    check (app.is_partial_date(birth_year, birth_month, birth_day, birth_approximate)),

  constraint persons_death_date_check
    check (app.is_partial_date(death_year, death_month, death_day, death_approximate)),

  -- Një datë vdekjeje kërkon statusin DECEASED. E kundërta lejohet:
  -- dihet që ka vdekur, por jo kur.
  constraint persons_death_status_check
    check (death_year is null or life_status = 'DECEASED'),

  constraint persons_deleted_check
    check ((deleted_at is null) = (delete_op_id is null))
);

alter table app.persons owner to app_owner;
alter table app.persons enable row level security;

-- Personat e një operacioni, për koshin dhe rikthimin
create index persons_delete_operation_idx
  on app.persons (tree_id, delete_op_id)
  where delete_op_id is not null;

-- 4. Versioni dhe audit-i
create trigger persons_bump_version
  before update on app.persons
  for each row execute function app.bump_version();

create trigger persons_audit
  after insert or update or delete on app.persons
  for each row execute function audit.record_change();

create trigger delete_operations_audit
  after insert or update or delete on app.delete_operations
  for each row execute function audit.record_change();
