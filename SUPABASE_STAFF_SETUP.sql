alter table public.profiles
  add column if not exists managed_by_id uuid references public.profiles(id) on delete set null;

alter table public.profiles
  add column if not exists is_active boolean not null default true;

alter table public.profiles
  add column if not exists email text;

create index if not exists profiles_managed_by_id_idx
  on public.profiles (managed_by_id);

create index if not exists profiles_role_verified_idx
  on public.profiles (role, is_verified, is_active);

alter table public.profiles enable row level security;

drop policy if exists "owners_manage_their_staff" on public.profiles;
create policy "owners_manage_their_staff"
on public.profiles
for all
to authenticated
using (
  auth.uid() = id
  or (
    role = 'staff'
    and managed_by_id = auth.uid()
  )
)
with check (
  auth.uid() = id
  or (
    role = 'staff'
    and managed_by_id = auth.uid()
  )
);

drop policy if exists "staff_can_read_owner_scope" on public.court_services;
create policy "staff_can_read_owner_scope"
on public.court_services
for select
to authenticated
using (
  owner_id = auth.uid()
  or owner_id in (
    select managed_by_id
    from public.profiles
    where id = auth.uid()
      and role = 'staff'
      and is_active = true
  )
);

drop policy if exists "staff_can_write_sales_owner_scope" on public.inventory_transactions;
create policy "staff_can_write_sales_owner_scope"
on public.inventory_transactions
for insert
to authenticated
with check (
  owner_id = auth.uid()
  or owner_id in (
    select managed_by_id
    from public.profiles
    where id = auth.uid()
      and role = 'staff'
      and is_active = true
  )
);
