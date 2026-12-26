-- RLS për personat, variantet dhe operacionet e fshirjes (A-01, A-06, SEC-04, SEC-21).
-- Politikat vendosin cilët rreshta duken. Fushat i fsheh app.visible_person().
-- authenticated nuk merr ende SELECT: grant-et vijnë në hapin 2, bashkë me maskimin.

-- 1. Trungjet ku përdoruesi i kyçur është Owner aktiv.
-- SECURITY DEFINER dhe pa parametra, për të njëjtat arsye si app.my_tree_ids().
create function app.my_owned_tree_ids()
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
    and m.role = 'OWNER'
    and m.status = 'ACTIVE'
    and t.status <> 'DELETING';
$$;

alter function app.my_owned_tree_ids() owner to app_owner;
grant execute on function app.my_owned_tree_ids() to authenticated;

-- 2. Personat: anëtari sheh ata që nuk janë në kosh, Owner-i i sheh të gjithë
create policy persons_select_member on app.persons
  for select
  to authenticated
  using (
    (deleted_at is null and tree_id in (select app.my_tree_ids()))
    or tree_id in (select app.my_owned_tree_ids())
  );

-- 3. Variantet: duken vetëm kur duket personi. Pyetja te persons kalon vetë
-- nga politika e mësipërme, prandaj rregulli i koshit shkruhet vetëm një herë.
create policy person_name_variants_select_member on app.person_name_variants
  for select
  to authenticated
  using (
    exists (
      select 1
      from app.persons as p
      where p.tree_id = person_name_variants.tree_id
        and p.id = person_name_variants.person_id
    )
  );

-- 4. Operacionet e fshirjes: vetëm Owner-i, sepse vetëm ai e sheh koshin
create policy delete_operations_select_owner on app.delete_operations
  for select
  to authenticated
  using (tree_id in (select app.my_owned_tree_ids()));
