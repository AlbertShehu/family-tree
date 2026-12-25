-- Funksionet ndihmëse të anëtarësisë dhe RLS-ja (A-01, AR-02, SEC-04, SEC-21).

-- 1. Përdoruesi i kërkesës: e njëjta vlerë që kthen auth.uid().
-- Lexohet drejtpërdrejt, sepse app_owner nuk ka qasje te skema auth.
create function app.current_user_id()
returns uuid
language sql
stable
set search_path = ''
as $$
  select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid;
$$;

-- 2. Trungjet e përdoruesit të kyçur.
-- SECURITY DEFINER, sepse RLS-ja e memberships nuk mund të lexojë vetë
-- memberships pa u kthyer në rreth. Nuk merr parametra, prandaj askush
-- nuk pyet dot për trungjet e një tjetri.
create function app.my_tree_ids()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.tree_id
  from app.memberships as m
  join app.trees as t on t.id = m.tree_id
  where m.user_id = app.current_user_id()
    and m.status = 'ACTIVE'
    and t.status <> 'DELETING';
$$;

-- 3. Kontrolli i rolit për funksionet e shkrimit. Kthen rolin e përdoruesit.
-- Një trung i huaj jep të njëjtin gabim si një trung që nuk ekziston.
create function app.require_member(p_tree_id uuid)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  member_role text;
begin
  if app.current_user_id() is null then
    raise exception 'not_authenticated';
  end if;

  select m.role into member_role
  from app.memberships as m
  join app.trees as t on t.id = m.tree_id
  where m.tree_id = p_tree_id
    and m.user_id = app.current_user_id()
    and m.status = 'ACTIVE'
    and t.status <> 'DELETING';

  if member_role is null then
    raise exception 'tree_not_found';
  end if;

  return member_role;
end;
$$;

create function app.require_owner(p_tree_id uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if app.require_member(p_tree_id) <> 'OWNER' then
    raise exception 'not_owner';
  end if;
end;
$$;

alter function app.current_user_id() owner to app_owner;
alter function app.my_tree_ids() owner to app_owner;
alter function app.require_member(uuid) owner to app_owner;
alter function app.require_owner(uuid) owner to app_owner;

-- Vetëm ky funksion i duhet RLS-së. Të tjerët thirren nga funksionet e shkrimit.
grant execute on function app.my_tree_ids() to authenticated;

-- 4. RLS: anëtari sheh trungjet e veta dhe anëtarët aktivë të tyre
create policy trees_select_member on app.trees
  for select
  to authenticated
  using (id in (select app.my_tree_ids()));

create policy memberships_select_member on app.memberships
  for select
  to authenticated
  using (status = 'ACTIVE' and tree_id in (select app.my_tree_ids()));

-- Emri i shfaqur i anëtarëve të tjerë. Pyetja te memberships kalon vetë
-- nga RLS-ja e mësipërme, prandaj kthen vetëm anëtarët e trungjeve të mia.
create policy profiles_select_member on app.profiles
  for select
  to authenticated
  using (user_id in (select m.user_id from app.memberships as m));

grant select (id, name, status, deletion_due_at, created_at)
  on app.trees to authenticated;

grant select (tree_id, user_id, role, joined_at)
  on app.memberships to authenticated;
