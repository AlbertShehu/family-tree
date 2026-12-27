begin;

create extension if not exists pgtap with schema extensions;

select plan(18);

-- Shkurtim: a është me siguri i rritur në ditën e dhënë?
create function pg_temp.rritur(
  p_today date, p_year integer, p_month integer default null,
  p_day integer default null, p_approximate boolean default false
)
returns boolean
language sql
as $$
  select app.is_certainly_adult(p_year, p_month, p_day, p_approximate, p_today);
$$;

-- 1. Data e plotë
select is(pg_temp.rritur('2026-05-09', 2008, 5, 10), false, 'Një ditë para 18-vjetorit: jo');
select is(pg_temp.rritur('2026-05-10', 2008, 5, 10), true, 'Në ditën e 18-vjetorit: po');
select is(pg_temp.rritur('2026-05-10', 1950, 1, 1), true, 'I lindur në vitin 1950: po');
select is(pg_temp.rritur('2026-05-10', 2030, 1, 1), false, 'Datë lindjeje në të ardhmen: jo');

-- 2. 29 shkurti
select is(pg_temp.rritur('2026-02-28', 2008, 2, 29), false, 'I lindur më 29 shkurt, më 28 shkurt: jo');
select is(pg_temp.rritur('2026-03-01', 2008, 2, 29), true, 'I lindur më 29 shkurt, më 1 mars: po');
select is(pg_temp.rritur('2028-02-29', 2010, 3, 1), false, 'Sot 29 shkurt, i lindur më 1 mars: jo');

-- 3. Viti dhe muaji: llogaritet dita e fundit e muajit
select is(pg_temp.rritur('2026-05-30', 2008, 5), false, 'Maj 2008, më 30 maj: jo');
select is(pg_temp.rritur('2026-05-31', 2008, 5), true, 'Maj 2008, më 31 maj: po');
select is(pg_temp.rritur('2026-12-31', 2008, 12), true, 'Dhjetor 2008, më 31 dhjetor: po');

-- 4. Vetëm viti: llogaritet 31 dhjetori
select is(pg_temp.rritur('2026-12-30', 2008), false, 'Viti 2008, më 30 dhjetor: jo');
select is(pg_temp.rritur('2026-12-31', 2008), true, 'Viti 2008, më 31 dhjetor: po');

-- 5. Viti i përafërt: shtohen 10 vjet
select is(pg_temp.rritur('2026-12-30', 1998, null, null, true), false, 'Rreth 1998, më 30 dhjetor: jo');
select is(pg_temp.rritur('2026-12-31', 1998, null, null, true), true, 'Rreth 1998, më 31 dhjetor: po');
select is(pg_temp.rritur('2026-12-31', 2005, null, null, true), false, 'Rreth 2005: jo');

-- 6. Pa vit lindjeje
select is(pg_temp.rritur('2026-12-31', null), false, 'Pa vit lindjeje: jo');

-- 7. Të drejtat
select is(
  (
    select pg_get_userbyid(proowner)::text
    from pg_proc
    where oid = 'app.is_certainly_adult(integer,integer,integer,boolean,date)'::regprocedure
  ),
  'app_owner',
  'Funksionin e zotëron app_owner'
);

select ok(
  not has_function_privilege(
    'anon', 'app.is_certainly_adult(integer,integer,integer,boolean,date)', 'EXECUTE'
  ),
  'anon nuk e ekzekuton funksionin'
);

select * from finish();

rollback;
