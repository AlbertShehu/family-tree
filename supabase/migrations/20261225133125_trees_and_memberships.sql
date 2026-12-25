-- Trungjet dhe anëtarësia (A-01 deri A-04, FR-60, FR-61, FR-66 deri FR-69).

-- 1. Trungjet.
-- created_by, updated_by dhe deletion_requested_by nuk kanë çelës të huaj,
-- që një llogari të mund të fshihet pa prekur trungun.
create table app.trees (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  status text not null default 'ACTIVE',
  deletion_requested_at timestamptz,
  deletion_requested_by uuid,
  deletion_due_at timestamptz,
  created_by uuid not null,
  updated_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint trees_name_check check (
    char_length(name) between 1 and 100
    and name !~ '^\s|\s$'
  ),

  constraint trees_status_check
    check (status in ('ACTIVE', 'PENDING_DELETION', 'DELETING')),

  -- Një trung aktiv nuk ka të dhëna fshirjeje. Të tjerët kanë gjithmonë afat.
  -- deletion_requested_by mungon kur fshirjen e nis sistemi.
  constraint trees_deletion_check check (
    case
      when status = 'ACTIVE' then
        deletion_requested_at is null
        and deletion_requested_by is null
        and deletion_due_at is null
      else
        deletion_requested_at is not null
        and deletion_due_at is not null
    end
  )
);

alter table app.trees owner to app_owner;
alter table app.trees enable row level security;

-- 2. Anëtarësia. Një rresht për përdorues dhe trung: kur dikush kthehet,
-- ndryshon rreshti ekzistues dhe historia mbetet te audit log-u.
create table app.memberships (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null references app.trees (id) on delete restrict,
  user_id uuid not null references app.profiles (user_id) on delete restrict,
  role text not null,
  status text not null default 'ACTIVE',
  joined_at timestamptz not null default now(),
  ended_at timestamptz,

  constraint memberships_tree_user_key unique (tree_id, user_id),

  constraint memberships_role_check
    check (role in ('OWNER', 'VIEWER')),

  constraint memberships_status_check
    check (status in ('ACTIVE', 'LEFT', 'REVOKED', 'CLOSED')),

  constraint memberships_ended_check
    check ((status = 'ACTIVE') = (ended_at is null))
);

-- RLS do të kërkojë trungjet aktive të përdoruesit në çdo lexim
create index memberships_active_user_idx
  on app.memberships (user_id)
  where status = 'ACTIVE';

alter table app.memberships owner to app_owner;
alter table app.memberships enable row level security;

-- 3. Audit-i. Te trees, ID-ja e trungut është vetë kolona id.
create trigger trees_audit
  after insert or update or delete on app.trees
  for each row execute function audit.record_change('id');

create trigger memberships_audit
  after insert or update or delete on app.memberships
  for each row execute function audit.record_change();

