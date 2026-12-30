begin;

create extension if not exists pgtap with schema extensions;

select plan(9);

-- Tabelat
select is_empty(
  $$
    select c.oid::regclass
    from pg_class as c
    where c.relnamespace = 'app'::regnamespace
      and c.relkind in ('r', 'p')
      and not c.relrowsecurity
  $$,
  'Çdo tabelë në app ka RLS aktive'
);

select is_empty(
  $$
    select c.oid::regclass
    from pg_class as c
    join pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (
        has_table_privilege('authenticated', c.oid, 'INSERT, UPDATE, DELETE, TRUNCATE')
        or has_any_column_privilege('authenticated', c.oid, 'INSERT, UPDATE')
      )
  $$,
  'authenticated nuk shkruan drejtpërdrejt në asnjë tabelë'
);

select is_empty(
  $$
    select c.oid::regclass
    from pg_class as c
    join pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (
        has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE')
        or has_any_column_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE')
      )
  $$,
  'anon nuk ka asnjë të drejtë mbi tabelat'
);

select is_empty(
  $$
    select c.oid::regclass
    from pg_class as c
    where c.relnamespace = 'api'::regnamespace
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
  $$,
  'Skema api nuk përmban tabela ose view'
);

-- Funksionet
select is_empty(
  $$
    select p.oid::regprocedure
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and has_function_privilege('anon', p.oid, 'EXECUTE')
  $$,
  'anon nuk ekzekuton asnjë funksion'
);

select is_empty(
  $$
    select p.oid::regprocedure
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    cross join aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) as a
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and a.grantee = 0
  $$,
  'Asnjë funksion nuk ka EXECUTE për PUBLIC'
);

-- Lista e miratuar. Çdo funksion i ri për authenticated shtohet këtu,
-- në të njëjtën PR me migrimin e tij.
select is(
  (
    select coalesce(
      array_agg(p.oid::regprocedure::text order by p.oid::regprocedure::text collate "C"),
      array[]::text[]
    )
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and has_function_privilege('authenticated', p.oid, 'EXECUTE')
  ),
        array[
    'api.changes_since(uuid,uuid,integer)',
    'api.complete_profile(text,text,boolean)',
    'api.create_person(uuid,text,text,text,text,text,text[],text,text,integer,integer,integer,boolean,text,integer,integer,integer,boolean,text,text,text)',
    'api.create_tree(text)',
    'api.create_union(uuid,uuid,uuid,text)',
    'api.delete_link(uuid,uuid,integer)',
    'api.delete_person(uuid,uuid,integer,integer)',
    'api.delete_union(uuid,uuid,integer,integer)',
    'api.downgrade_self(uuid)',
    'api.get_line(uuid,uuid,text,integer,text[],text[],boolean)',
    'api.get_person(uuid,uuid)',
    'api.get_tree(uuid,uuid,integer)',
    'api.history(uuid,uuid,timestamp with time zone,uuid)',
    'api.leave_tree(uuid)',
    'api.link_parent(uuid,uuid,uuid,text,text,uuid)',
    'api.list_members(uuid)',
    'api.list_persons(uuid,text,text,uuid)',
    'api.my_profile()',
    'api.my_trees()',
    'api.rename_tree(uuid,text)',
    'api.restore_operation(uuid,uuid)',
    'api.restore_preview(uuid,uuid)',
    'api.revoke_viewer(uuid,uuid)',
    'api.search_persons(uuid,text)',
    'api.set_restricted(uuid,uuid,boolean)',
    'api.siblings(uuid,uuid)',
    'api.trash(uuid)',
    'api.update_display_name(text)',
    'api.update_language(text)',
    'api.update_link(uuid,uuid,integer,text,text,uuid)',
    'api.update_person(uuid,uuid,integer,text,text,text,text,text,text[],text,text,integer,integer,integer,boolean,text,integer,integer,integer,boolean,text,text,text)',
    'api.update_union(uuid,uuid,integer,text)',
    'app.is_certainly_adult(integer,integer,integer,boolean,date)',
    'app.my_owned_tree_ids()',
    'app.my_tree_ids()',
    'app.trash_expires_at(timestamp with time zone)',
    'app.visible_link(uuid,uuid[])',
    'app.visible_person(uuid,uuid[])',
    'app.visible_union(uuid,uuid[])'
  ],
  'authenticated ekzekuton vetëm funksionet e miratuara'
);

select is_empty(
  $$
    select p.oid::regprocedure
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('api', 'app', 'system', 'admin', 'audit', 'security')
      and p.prosecdef
      and not (
        coalesce('search_path=""' = any (p.proconfig), false)
        and (
          pg_get_userbyid(p.proowner) = 'app_owner'
          or (
            n.nspname = 'audit'
            and pg_get_userbyid(p.proowner) in ('audit_writer', 'audit_reader')
          )
        )
      )
  $$,
  'Çdo funksion SECURITY DEFINER ka search_path bosh dhe pronarin e duhur'
);

-- Maskimi (K-AR-3): çdo tabelë lexohet vetëm nga funksioni që e maskon.
-- Përjashtim është api.trash(): koshin e sheh vetëm Owner-i, dhe ai i sheh të gjitha fushat.
-- Funksionet e shkrimit janë SECURITY DEFINER dhe volatile, prandaj nuk hyjnë këtu.
select is_empty(
  $$
    select p.oid::regprocedure, m.tabelat
    from pg_proc as p
    join pg_namespace as n on n.oid = p.pronamespace
    cross join (values
      ('persons|person_name_variants', array['app.visible_person(uuid,uuid[])', 'api.trash(uuid)']),
      ('unions', array['app.visible_union(uuid,uuid[])', 'app.visible_link(uuid,uuid[])', 'api.trash(uuid)']),
      ('parent_child', array['app.visible_link(uuid,uuid[])', 'api.trash(uuid)'])
    ) as m (tabelat, lejohen)
    where n.nspname in ('api', 'app', 'system', 'admin')
      and has_function_privilege('authenticated', p.oid, 'EXECUTE')
      and (not p.prosecdef or p.provolatile <> 'v')
      and p.prosrc ~ format('app\.(%s)\M', m.tabelat)
      and p.oid <> all (m.lejohen::regprocedure[])
  $$,
  'Personat, bashkimet dhe lidhjet lexohen vetëm nga funksionet që maskojnë'
);

select * from finish();

rollback;
