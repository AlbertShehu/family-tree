-- Funksionet api të profilit (FR-01, FR-03, FR-50, A-18).
-- Gabimet kthehen me kode të qëndrueshme, që React i kthen në tekst.

grant usage on schema api to authenticated;

-- 1. Pastrimi dhe kontrolli i vlerave, i përbashkët për funksionet më poshtë
create function app.clean_display_name(p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  cleaned text := regexp_replace(p_value, '^\s+|\s+$', '', 'g');
begin
  if cleaned is null or char_length(cleaned) not between 1 and 80 then
    raise exception 'invalid_display_name';
  end if;

  return cleaned;
end;
$$;

create function app.check_language(p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_value is null or p_value not in ('sq', 'de', 'en') then
    raise exception 'invalid_language';
  end if;

  return p_value;
end;
$$;

-- 2. Profili im. Pa rresht do të thotë që profili nuk është plotësuar ende.
-- Filtri duhet, sepse RLS-ja lejon edhe profilet e anëtarëve të tjerë.
create function api.my_profile()
returns table (display_name text, language text)
language sql
stable
set search_path = ''
as $$
  select p.display_name, p.language
  from app.profiles as p
  where p.user_id = (select auth.uid());
$$;

-- 3. Plotësimi i profilit, vetëm një herë
create function api.complete_profile(
  p_display_name text,
  p_language text,
  p_confirms_age boolean
)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  current_user_id uuid := app.current_user_id();
begin
  if current_user_id is null then
    raise exception 'not_authenticated';
  end if;

  if p_confirms_age is not true then
    raise exception 'age_not_confirmed';
  end if;

  insert into app.profiles (user_id, display_name, language, age_confirmed_at)
  values (
    current_user_id,
    app.clean_display_name(p_display_name),
    app.check_language(p_language),
    now()
  )
  on conflict (user_id) do nothing;

  if not found then
    raise exception 'profile_exists';
  end if;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 4. Ndryshimet e profilit
create function api.update_display_name(p_display_name text)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  current_user_id uuid := app.current_user_id();
begin
  if current_user_id is null then
    raise exception 'not_authenticated';
  end if;

  update app.profiles
  set display_name = app.clean_display_name(p_display_name), updated_at = now()
  where user_id = current_user_id;

  if not found then
    raise exception 'profile_not_found';
  end if;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

create function api.update_language(p_language text)
returns void
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  current_user_id uuid := app.current_user_id();
begin
  if current_user_id is null then
    raise exception 'not_authenticated';
  end if;

  update app.profiles
  set language = app.check_language(p_language), updated_at = now()
  where user_id = current_user_id;

  if not found then
    raise exception 'profile_not_found';
  end if;
exception
  when lock_not_available or deadlock_detected then
    raise exception 'busy_retry';
end;
$$;

-- 5. Pronari dhe të drejtat, funksion pas funksioni
alter function app.clean_display_name(text) owner to app_owner;
alter function app.check_language(text) owner to app_owner;
alter function api.my_profile() owner to app_owner;
alter function api.complete_profile(text, text, boolean) owner to app_owner;
alter function api.update_display_name(text) owner to app_owner;
alter function api.update_language(text) owner to app_owner;

grant execute on function api.my_profile() to authenticated;
grant execute on function api.complete_profile(text, text, boolean) to authenticated;
grant execute on function api.update_display_name(text) to authenticated;
grant execute on function api.update_language(text) to authenticated;
