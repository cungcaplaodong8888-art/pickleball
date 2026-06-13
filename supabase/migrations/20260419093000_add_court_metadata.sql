alter table public.courts
  add column if not exists court_type text;

alter table public.courts
  add column if not exists amenities text[] default '{}'::text[];

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'courts_court_type_check'
  ) then
    alter table public.courts
      add constraint courts_court_type_check
      check (court_type is null or court_type in ('indoor', 'outdoor'));
  end if;
end $$;

update public.courts
set amenities = '{}'::text[]
where amenities is null;
