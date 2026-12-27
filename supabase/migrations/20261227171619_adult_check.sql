-- Llogaritja e moshës për privatësinë (A-13, SEC-34).

-- A është personi me siguri 18 vjeç ose më shumë në ditën p_today?
-- Llogaritet nga data më e vonë e mundshme e lindjes. Në dyshim kthen false,
-- dhe personi trajtohet si i mitur.
-- Dita e sotme vjen si parametër, që testet të provojnë çdo datë.
create function app.is_certainly_adult(
  p_year integer,
  p_month integer,
  p_day integer,
  p_approximate boolean,
  p_today date
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_year is null then false
    else
      case
        -- "Rreth vitit 1950": deri në 10 vjet më vonë
        when p_approximate then make_date(p_year + 10, 12, 31)
        when p_month is null then make_date(p_year, 12, 31)
        -- Dita e fundit e muajit
        when p_day is null then
          (make_date(p_year, p_month, 1) + interval '1 month' - interval '1 day')::date
        else make_date(p_year, p_month, p_day)
      end <= p_today - interval '18 years'
  end;
$$;

alter function app.is_certainly_adult(integer, integer, integer, boolean, date) owner to app_owner;
