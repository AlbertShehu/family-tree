-- Audit-i shënon edhe operacionin e fshirjes (A-06, A-07).

-- E njëjta punë si më parë, me një kolonë më shumë: op_id lexohet nga
-- delete_op_id i rreshtit. Te rikthimi vlera e re është bosh, prandaj
-- merret e vjetra, dhe fshirja e rikthimi mbajnë të njëjtin operacion.
-- Tabelat pa këtë kolonë e lënë op_id bosh.
create or replace function audit.record_change()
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
    table_name, row_id, operation, old, new, op_id
  )
  values (
    (current_row ->> coalesce(tg_argv[0], 'tree_id'))::uuid,
    actor.actor_type, actor.actor_user_id, actor.actor_name,
    actor.reason, actor.reference,
    tg_table_name, (current_row ->> 'id')::uuid, tg_op, old_row, new_row,
    coalesce(new_row ->> 'delete_op_id', old_row ->> 'delete_op_id')::uuid
  );

  return null;
end;
$$;
