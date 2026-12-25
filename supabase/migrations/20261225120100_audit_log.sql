-- Audit log-u: historiku i ndryshimeve në tabelat e trungut (A-07, SEC-30, SEC-31).

-- 1. Tabela. Pronar është postgres, jo app_owner, që funksionet e aplikacionit
-- të mos kenë asnjë të drejtë mbi historikun.
-- Pa çelësa të huaj, që log-u të mbijetojë pas fshirjes së të dhënave.
create table audit.log (
  id uuid primary key default gen_random_uuid(),
  at timestamptz not null default clock_timestamp(),
  tree_id uuid not null,

  -- Kush
  actor_type text not null,
  actor_user_id uuid,
  actor_name text,
  reason text,
  reference text,

  -- Çfarë
  table_name text not null,
  row_id uuid not null,
  operation text not null,
  old jsonb,
  new jsonb,
  op_id uuid,

  constraint log_actor_type_check
    check (actor_type in ('USER', 'SYSTEM', 'ADMINISTRATOR')),

  constraint log_operation_check
    check (operation in ('INSERT', 'UPDATE', 'DELETE')),

  -- Çdo lloj aktori ka të dhënat e veta të detyrueshme
  constraint log_actor_details_check check (
    case actor_type
      when 'USER' then actor_user_id is not null
      when 'SYSTEM' then actor_name is not null
      when 'ADMINISTRATOR' then
        actor_name is not null and reason is not null and reference is not null
    end
  ),

  -- INSERT ka vetëm vlerën e re, DELETE vetëm të vjetrën, UPDATE të dyja
  constraint log_values_check check (
    (old is not null) = (operation in ('UPDATE', 'DELETE'))
    and (new is not null) = (operation in ('INSERT', 'UPDATE'))
  )
);

-- 2. audit_writer mund vetëm të shtojë rreshta
grant usage on schema audit to audit_writer;
grant insert on audit.log to audit_writer;

-- 3. Rreshtat ekzistues nuk ndryshohen dhe nuk fshihen, as nga pronari
create function audit.refuse_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log_immutable'
    using detail = format('%s nuk lejohet në audit.log', tg_op);
end;
$$;

create trigger log_refuse_change
  before update or delete or truncate on audit.log
  for each statement
  execute function audit.refuse_change();
