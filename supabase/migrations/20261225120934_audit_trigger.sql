-- Trigger-i që shkruan audit log-un, dhe aktori i nxjerrë nga sesioni (A-07, AR-06).

-- 1. Kush po e bën ndryshimin. Vendos sesioni i databazës, jo një parametër.
create function audit.current_actor(
  out actor_type text,
  out actor_user_id uuid,
  out actor_name text,
  out reason text,
  out reference text
)
language plpgsql
stable
set search_path = ''
as $$
begin
  actor_name := nullif(current_setting('audit.actor_name', true), '');

  -- Worker-i dhe operatori kontrollohen të parët, që të mos
  -- paraqiten dot si përdorues duke vendosur vetë një JWT.
  if session_user = 'app_system' then
    actor_type := 'SYSTEM';
    actor_name := coalesce(actor_name, 'worker');
    return;
  end if;

  if session_user = 'app_admin' then
    actor_type := 'ADMINISTRATOR';
    reason := nullif(current_setting('audit.reason', true), '');
    reference := nullif(current_setting('audit.reference', true), '');
    return;
  end if;

  -- Përdoruesi: e njëjta vlerë që kthen auth.uid()
  actor_user_id :=
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid;

  if actor_user_id is not null then
    actor_type := 'USER';
    actor_name := null;
    return;
  end if;

  -- pg_cron dhe migrimet
  if pg_has_role(session_user, 'postgres', 'MEMBER') then
    actor_type := 'SYSTEM';
    actor_name := coalesce(actor_name, session_user);
    return;
  end if;

  raise exception 'audit_actor_unknown';
end;
$$;

-- 2. Regjistrimi. Argumenti i trigger-it është kolona që mban ID-në e trungut:
-- tree_id si parazgjedhje, ose id për vetë tabelën e trungjeve.
create function audit.record_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor record;
  old_row jsonb;
  new_row jsonb;
  current_row jsonb;
begin
  if tg_op in ('UPDATE', 'DELETE') then
    old_row := to_jsonb(old);
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    new_row := to_jsonb(new);
  end if;

  current_row := coalesce(new_row, old_row);

  select * into actor from audit.current_actor();

  insert into audit.log (
    tree_id, actor_type, actor_user_id, actor_name, reason, reference,
    table_name, row_id, operation, old, new
  )
  values (
    (current_row ->> coalesce(tg_argv[0], 'tree_id'))::uuid,
    actor.actor_type, actor.actor_user_id, actor.actor_name,
    actor.reason, actor.reference,
    tg_table_name, (current_row ->> 'id')::uuid, tg_op, old_row, new_row
  );

  return null;
end;
$$;

-- 3. Të dy funksionet i zotëron audit_writer, që ka vetëm INSERT.
-- Pronari i ri duhet të ketë CREATE te skema vetëm gjatë kalimit.
grant create on schema audit to audit_writer;
alter function audit.current_actor() owner to audit_writer;
alter function audit.record_change() owner to audit_writer;
revoke create on schema audit from audit_writer;

