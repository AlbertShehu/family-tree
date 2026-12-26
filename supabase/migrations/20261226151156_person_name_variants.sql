-- Variantet e emrit (A-10, A-11, FR-11): forma të tjera të emrit të një personi.
-- Shtohen dhe hiqen, por nuk ndryshohen dhe nuk kanë kosh të vetin.
-- Historia e tyre mbetet te audit log-u.
-- RLS aktivizohet pa asnjë politikë dhe pa asnjë grant, si te app.persons.
create table app.person_name_variants (
  id uuid primary key default gen_random_uuid(),
  tree_id uuid not null,
  person_id uuid not null,
  name text not null,
  created_by uuid not null,
  created_at timestamptz not null default now(),

  -- Varianti dhe personi janë gjithmonë në të njëjtin trung (AR-03)
  constraint person_name_variants_person_fkey
    foreign key (tree_id, person_id)
    references app.persons (tree_id, id) on delete restrict,

  -- I njëjti variant nuk shkruhet dy herë për një person
  constraint person_name_variants_person_name_key unique (tree_id, person_id, name),

  constraint person_name_variants_name_check check (
    char_length(name) between 1 and 100
    and name !~ '^\s|\s$'
  )
);

alter table app.person_name_variants owner to app_owner;
alter table app.person_name_variants enable row level security;

create trigger person_name_variants_audit
  after insert or update or delete on app.person_name_variants
  for each row execute function audit.record_change();
