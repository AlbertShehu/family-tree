-- Historiku i ndryshimeve dhe detajet e një version_conflict
-- (FR-18, FR-95, SEC-31, Hapi 4, "Leximet").

-- 1. audit_reader vetëm lexon audit log-un. Asnjë rol i aplikacionit nuk e merr këtë
-- rol: app_owner ekzekuton vetëm funksionin audit.read_log().
create role audit_reader nologin nobypassrls;
grant audit_reader to postgres with inherit true, set true;

grant usage on schema audit to audit_reader, app_owner;
grant select on audit.log to audit_reader;

-- Kontrolli i Owner-it, brenda audit.read_log()
grant usage on schema app to audit_reader;
grant execute on function app.my_owned_tree_ids() to audit_reader;

create index log_tree_at_idx on audit.log (tree_id, at desc, id desc);
create index log_tree_row_idx on audit.log (tree_id, row_id);

-- 2. Leximi i papërpunuar, me më së shumti 50 rreshta, nga më i riu. Bosh për këdo që nuk
-- është Owner. Emri, arsyeja dhe referenca e operatorit nuk kthehen.
--   p_item_id: vetëm ky rekord. Për një person edhe variantet, lidhjet dhe bashkimet e tij.
--   p_before_at, p_before_id: rreshti i fundit i faqes së mëparshme.
--   p_after_version: vetëm ndryshimet e p_item_id pas këtij versioni.
create function audit.read_log(
  p_tree_id uuid,
  p_item_id uuid,
  p_before_at timestamptz,
  p_before_id uuid,
  p_after_version integer
)
returns table (
  id uuid,
  at timestamptz,
  actor_type text,
  actor_user_id uuid,
  table_name text,
  row_id uuid,
  operation text,
  old jsonb,
  new jsonb,
  op_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    l.id, l.at, l.actor_type, l.actor_user_id, l.table_name, l.row_id, l.operation,
    l.old, l.new, l.op_id
  from audit.log as l
  where l.tree_id = p_tree_id
    and p_tree_id in (select app.my_owned_tree_ids())
    and (p_before_at is null or (l.at, l.id) < (p_before_at, p_before_id))
    and (
      p_item_id is null
      or l.row_id = p_item_id
      or p_item_id::text in (
        coalesce(l.new, l.old) ->> 'person_id',
        coalesce(l.new, l.old) ->> 'parent_id',
        coalesce(l.new, l.old) ->> 'child_id',
        coalesce(l.new, l.old) ->> 'partner_a_id',
        coalesce(l.new, l.old) ->> 'partner_b_id'
      )
    )
    and (
      p_after_version is null
      or (l.row_id = p_item_id and (l.new ->> 'version')::integer > p_after_version)
      -- Variantet nuk kanë version. Çdo ruajtje e shkruan së pari personin, pastaj
      -- variantet, prandaj të rejat vijnë pas ndryshimit të parë të personit.
      or (
        l.table_name = 'person_name_variants'
        and l.at > (
          select min(f.at)
          from audit.log as f
          where f.tree_id = p_tree_id
            and f.row_id = p_item_id
            and (f.new ->> 'version')::integer > p_after_version
        )
      )
    )
    -- Kur ndryshojnë vetëm variantet, rreshti i personit ka vetëm version të ri
    and (
      l.operation <> 'UPDATE'
      or l.old - array['version', 'updated_at', 'updated_by']
        <> l.new - array['version', 'updated_at', 'updated_by']
    )
  order by l.at desc, l.id desc
  limit 50;
$$;

-- 3. E njëjta listë, e gatshme për faqen. Thirret vetëm nga dy funksionet më poshtë.
-- Emrat e personave nuk maskohen, sepse audit.read_log() kthen rreshta vetëm për Owner-in.
create function app.read_history(
  p_tree_id uuid,
  p_item_id uuid,
  p_before_at timestamptz,
  p_before_id uuid,
  p_after_version integer
)
returns table (
  id uuid,
  at timestamptz,
  actor_type text,
  actor_name text,
  item_type text,
  item_id uuid,
  action text,
  operation_id uuid,
  persons jsonb,
  account_name text,
  changes jsonb
)
language sql
stable
set search_path = ''
as $$
  select
    l.id,
    l.at,
    l.actor_type,
    actor.display_name,
    case l.table_name
      when 'trees' then 'TREE'
      when 'memberships' then 'MEMBER'
      when 'persons' then 'PERSON'
      when 'person_name_variants' then 'NAME_VARIANT'
      when 'unions' then 'UNION'
      when 'parent_child' then 'LINK'
    end,
    l.row_id,
    case
      when l.operation = 'INSERT' then 'CREATE'
      when l.operation = 'DELETE' then 'DELETE'
      when l.old ->> 'deleted_at' is null and l.new ->> 'deleted_at' is not null then 'DELETE'
      when l.old ->> 'deleted_at' is not null and l.new ->> 'deleted_at' is null then 'RESTORE'
      else 'UPDATE'
    end,
    l.op_id,
    -- Personi, dy partnerët, ose prindi dhe fëmija, me emrin që kanë tani
    (
      select coalesce(
        jsonb_agg(
          jsonb_build_object('id', p.id, 'first_name', p.first_name, 'last_name', p.last_name)
          order by k.position
        ),
        '[]'
      )
      from (values
        (1, case when l.table_name = 'persons' then l.row_id::text end),
        (2, l.content ->> 'person_id'),
        (3, l.content ->> 'parent_id'),
        (4, l.content ->> 'child_id'),
        (5, l.content ->> 'partner_a_id'),
        (6, l.content ->> 'partner_b_id')
      ) as k (position, person_id)
      join app.persons as p on p.tree_id = p_tree_id and p.id = k.person_id::uuid
    ),
    member.display_name,
    -- Fushat që ndryshuan. Te krijimi dhe te fshirja përfundimtare vetëm ato me vlerë.
    (
      select coalesce(
        jsonb_agg(
          jsonb_build_object('field', f.field, 'old', l.old -> f.field, 'new', l.new -> f.field)
          order by f.field
        ),
        '[]'
      )
      from jsonb_object_keys(l.content) as f (field)
      where coalesce(l.old -> f.field, 'null') <> coalesce(l.new -> f.field, 'null')
        -- Fushat teknike dhe ID-të, që faqja i merr nga kolonat e tjera
        and f.field <> all (array[
          'id', 'tree_id', 'version', 'created_by', 'updated_by', 'created_at', 'updated_at',
          'deleted_at', 'delete_op_id', 'person_id', 'parent_id', 'child_id', 'partner_a_id',
          'partner_b_id', 'user_id', 'joined_at', 'ended_at', 'deletion_requested_by'
        ])
    )
  from (
    select r.*, coalesce(r.new, r.old) as content
    from audit.read_log(p_tree_id, p_item_id, p_before_at, p_before_id, p_after_version) as r
  ) as l
  left join app.profiles as actor on actor.user_id = l.actor_user_id
  left join app.profiles as member on member.user_id = (l.content ->> 'user_id')::uuid
  order by l.at desc, l.id desc;
$$;

-- 4. Historiku i trungut ose i një rekordi, 50 ndryshime për faqe
create function api.history(
  p_tree_id uuid,
  p_item_id uuid default null,
  p_before_at timestamptz default null,
  p_before_id uuid default null
)
returns table (
  id uuid,
  at timestamptz,
  -- USER, SYSTEM ose ADMINISTRATOR
  actor_type text,
  -- Bosh kur llogaria është fshirë, dhe gjithmonë për SYSTEM dhe ADMINISTRATOR
  actor_name text,
  item_type text,
  item_id uuid,
  action text,
  -- I njëjtë për gjithçka që u fshi ose u rikthye bashkë
  operation_id uuid,
  persons jsonb,
  account_name text,
  changes jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
  select * from app.read_history(p_tree_id, p_item_id, p_before_at, p_before_id, null);
$$;

-- 5. Pas version_conflict: çfarë ndryshoi te një person, bashkim ose lidhje pas versionit
-- që kishte faqja. Bosh kur versioni është i njëjtë, p.sh. kur te një fshirje ndryshoi
-- vetëm numri i lidhjeve.
create function api.changes_since(p_tree_id uuid, p_item_id uuid, p_version integer)
returns table (
  id uuid,
  at timestamptz,
  actor_type text,
  actor_name text,
  item_type text,
  item_id uuid,
  action text,
  operation_id uuid,
  persons jsonb,
  account_name text,
  changes jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
  select h.*
  from app.read_history(p_tree_id, p_item_id, null, null, p_version) as h
  where p_item_id is not null and p_version is not null;
$$;

-- Pronari i ri duhet të ketë CREATE te skema vetëm gjatë kalimit
grant create on schema audit to audit_reader;
alter function audit.read_log(uuid, uuid, timestamptz, uuid, integer) owner to audit_reader;
revoke create on schema audit from audit_reader;
alter function app.read_history(uuid, uuid, timestamptz, uuid, integer) owner to app_owner;
alter function api.history(uuid, uuid, timestamptz, uuid) owner to app_owner;
alter function api.changes_since(uuid, uuid, integer) owner to app_owner;

grant execute on function audit.read_log(uuid, uuid, timestamptz, uuid, integer) to app_owner;
grant execute on function api.history(uuid, uuid, timestamptz, uuid) to authenticated;
grant execute on function api.changes_since(uuid, uuid, integer) to authenticated;
