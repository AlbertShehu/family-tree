-- Bashkimet dhe lidhjet prind-fëmijë (A-10, A-12, FR-20 deri FR-25).
-- RLS vendos cilët rreshta duken. authenticated nuk merr ende SELECT:
-- grant-et vijnë bashkë me maskimin e llojit, në PR 4.4.
-- Ciklet kontrollohen te funksioni i lidhjes, me trungun të bllokuar (PR 4.3).

-- 1. Kolonat që nuk ndryshohen kurrë, p.sh. partnerët e një bashkimi.
-- Emrat e kolonave vijnë si argumente të trigger-it.
create function app.keep_columns()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  col text;
begin
  foreach col in array tg_argv loop
    if to_jsonb(new) -> col is distinct from to_jsonb(old) -> col then
      raise exception using
        errcode = 'check_violation',
        constraint = tg_name,
        message = format('%s.%s nuk ndryshohet', tg_table_name, col);
    end if;
  end loop;

  return new;
end;
$$;

alter function app.keep_columns() owner to app_owner;

-- 2. Bashkimet: një çift, me ose pa martesë
create table app.unions (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null references app.trees (id) on delete restrict,
  partner_a_id uuid not null,
  partner_b_id uuid not null,
  type text not null default 'UNKNOWN',

  deleted_at timestamptz,
  delete_op_id uuid,

  version integer not null default 1,
  created_by uuid not null,
  updated_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint unions_tree_id_key unique (tree_id, id),

  constraint unions_partner_a_fkey foreign key (tree_id, partner_a_id)
    references app.persons (tree_id, id) on delete restrict,

  constraint unions_partner_b_fkey foreign key (tree_id, partner_b_id)
    references app.persons (tree_id, id) on delete restrict,

  constraint unions_delete_operation_fkey foreign key (tree_id, delete_op_id)
    references app.delete_operations (tree_id, id) on delete restrict,

  -- Partnerët ruhen gjithmonë në të njëjtin rend. Kështu (A, B) dhe (B, A)
  -- janë i njëjti çift, dhe askush nuk është partner me veten.
  constraint unions_partners_check check (partner_a_id < partner_b_id),

  constraint unions_type_check check (type in ('MARRIAGE', 'PARTNERSHIP', 'UNKNOWN')),

  constraint unions_deleted_check check ((deleted_at is null) = (delete_op_id is null))
);

alter table app.unions owner to app_owner;
alter table app.unions enable row level security;

-- Një bashkim aktiv për çift. Ata në kosh nuk numërohen.
create unique index unions_active_pair_key
  on app.unions (tree_id, partner_a_id, partner_b_id)
  where deleted_at is null;

create index unions_partner_b_idx on app.unions (tree_id, partner_b_id);

-- 3. Lidhjet prind-fëmijë
create table app.parent_child (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null references app.trees (id) on delete restrict,
  parent_id uuid not null,
  child_id uuid not null,

  -- Pa parazgjedhje: databaza nuk e shpall vetë një lidhje si të konfirmuar
  type text not null,
  certainty text not null,

  -- Përmes cilit çift vjen lidhja. Bosh kur njihet vetëm një prind.
  union_id uuid,

  deleted_at timestamptz,
  delete_op_id uuid,

  version integer not null default 1,
  created_by uuid not null,
  updated_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint parent_child_tree_id_key unique (tree_id, id),

  constraint parent_child_parent_fkey foreign key (tree_id, parent_id)
    references app.persons (tree_id, id) on delete restrict,

  constraint parent_child_child_fkey foreign key (tree_id, child_id)
    references app.persons (tree_id, id) on delete restrict,

  constraint parent_child_union_fkey foreign key (tree_id, union_id)
    references app.unions (tree_id, id) on delete restrict,

  constraint parent_child_delete_operation_fkey foreign key (tree_id, delete_op_id)
    references app.delete_operations (tree_id, id) on delete restrict,

  constraint parent_child_self_check check (parent_id <> child_id),

  constraint parent_child_type_check
    check (type in ('GENETIC', 'GESTATIONAL', 'ADOPTIVE', 'STEP')),

  constraint parent_child_certainty_check
    check (certainty in ('CONFIRMED', 'POSSIBLE', 'CONTESTED')),

  constraint parent_child_deleted_check
    check ((deleted_at is null) = (delete_op_id is null))
);

alter table app.parent_child owner to app_owner;
alter table app.parent_child enable row level security;

-- Një lidhje aktive për çdo prind dhe fëmijë, me një lloj të vetëm
create unique index parent_child_active_link_key
  on app.parent_child (tree_id, parent_id, child_id)
  where deleted_at is null;

create index parent_child_child_idx on app.parent_child (tree_id, child_id);

create index parent_child_union_idx
  on app.parent_child (tree_id, union_id)
  where union_id is not null;

-- 4. Prindi duhet të jetë partner në bashkimin e lidhjes (FR-22).
-- Mjafton kontrolli këtu, sepse partnerët e bashkimit nuk ndryshohen.
create function app.check_link_union()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.union_id is not null and not exists (
    select 1
    from app.unions as u
    where u.tree_id = new.tree_id
      and u.id = new.union_id
      and new.parent_id in (u.partner_a_id, u.partner_b_id)
  ) then
    raise exception using
      errcode = 'check_violation',
      constraint = 'parent_child_union_partner_check',
      message = 'prindi nuk është partner në këtë bashkim';
  end if;

  return new;
end;
$$;

alter function app.check_link_union() owner to app_owner;

create trigger parent_child_union_partner
  before insert or update of union_id on app.parent_child
  for each row execute function app.check_link_union();

-- 5. Kolonat e pandryshueshme, versioni dhe audit-i
create trigger unions_keep_columns
  before update on app.unions
  for each row execute function app.keep_columns('tree_id', 'partner_a_id', 'partner_b_id');

create trigger unions_version
  before update on app.unions
  for each row execute function app.bump_version();

create trigger unions_audit
  after insert or update or delete on app.unions
  for each row execute function audit.record_change();

create trigger parent_child_keep_columns
  before update on app.parent_child
  for each row execute function app.keep_columns('tree_id', 'parent_id', 'child_id');

create trigger parent_child_version
  before update on app.parent_child
  for each row execute function app.bump_version();

create trigger parent_child_audit
  after insert or update or delete on app.parent_child
  for each row execute function audit.record_change();

-- 6. RLS: anëtari sheh ato që nuk janë në kosh, Owner-i i sheh të gjitha
create policy unions_select_member on app.unions
  for select
  to authenticated
  using (
    (deleted_at is null and tree_id in (select app.my_tree_ids()))
    or tree_id in (select app.my_owned_tree_ids())
  );

create policy parent_child_select_member on app.parent_child
  for select
  to authenticated
  using (
    (deleted_at is null and tree_id in (select app.my_tree_ids()))
    or tree_id in (select app.my_owned_tree_ids())
  );
