-- Kaka Rajwadi Chai: shared demo backend for GitHub Pages
-- Paste this into Supabase SQL Editor and run it once.

create table if not exists public.owner_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  outlet text not null check (outlet in ('Gandhi Park', 'Sootmil')),
  created_at timestamptz not null default now()
);

create table if not exists public.orders (
  order_code text primary key,
  outlet text not null check (outlet in ('Gandhi Park', 'Sootmil')),
  fulfilment text not null,
  table_number text not null default '',
  customer_name text not null default 'Guest',
  items jsonb not null default '[]'::jsonb,
  total integer not null check (total >= 0),
  status text not null default 'New' check (status in ('New', 'Preparing', 'Ready', 'Completed')),
  payment_status text not null default 'Not paid',
  created_at timestamptz not null default now()
);

create table if not exists public.customer_feedback (
  id uuid primary key default gen_random_uuid(),
  outlet text not null default 'Unassigned' check (outlet in ('Gandhi Park', 'Sootmil', 'Unassigned')),
  customer_name text not null check (char_length(trim(customer_name)) between 1 and 80),
  rating smallint not null check (rating between 1 and 5),
  message text not null default '' check (char_length(message) <= 500),
  created_at timestamptz not null default now()
);

alter table public.owner_profiles enable row level security;
alter table public.orders enable row level security;
alter table public.customer_feedback enable row level security;

revoke all on public.owner_profiles from anon, authenticated;
revoke all on public.orders from anon, authenticated;
grant select on public.owner_profiles to authenticated;
grant insert on public.orders to anon, authenticated;
grant select on public.orders to authenticated;
grant update (status) on public.orders to authenticated;
revoke all on public.customer_feedback from anon, authenticated;
grant insert on public.customer_feedback to anon, authenticated;
grant select on public.customer_feedback to authenticated;

create policy "owners can read their own outlet profile"
on public.owner_profiles for select to authenticated
using (user_id = (select auth.uid()));

create policy "customers can submit demo orders"
on public.orders for insert to anon, authenticated
with check (
  outlet in ('Gandhi Park', 'Sootmil')
  and status = 'New'
  and payment_status in ('Paid (Demo)', 'Not paid')
);

create policy "owners can read only their outlet orders"
on public.orders for select to authenticated
using (
  exists (
    select 1 from public.owner_profiles p
    where p.user_id = (select auth.uid()) and p.outlet = orders.outlet
  )
);

create policy "owners can update status only for their outlet"
on public.orders for update to authenticated
using (
  exists (
    select 1 from public.owner_profiles p
    where p.user_id = (select auth.uid()) and p.outlet = orders.outlet
  )
)
with check (
  exists (
    select 1 from public.owner_profiles p
    where p.user_id = (select auth.uid()) and p.outlet = orders.outlet
  )
);

create policy "customers can submit feedback"
on public.customer_feedback for insert to anon, authenticated
with check (
  outlet in ('Gandhi Park', 'Sootmil')
  and
  char_length(trim(customer_name)) between 1 and 80
  and rating between 1 and 5
  and char_length(message) <= 500
);

create policy "owners can read feedback from their outlet"
on public.customer_feedback for select to authenticated
using (
  exists (
    select 1 from public.owner_profiles p
    where p.user_id = (select auth.uid()) and p.outlet = customer_feedback.outlet
  )
);

create or replace function public.create_owner_profile_from_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  selected_outlet text;
begin
  selected_outlet := new.raw_user_meta_data ->> 'outlet';
  if selected_outlet not in ('Gandhi Park', 'Sootmil') then
    raise exception 'Choose a valid Kaka Rajwadi outlet';
  end if;
  insert into public.owner_profiles (user_id, outlet)
  values (new.id, selected_outlet);
  return new;
end;
$$;

drop trigger if exists create_owner_profile_after_signup on auth.users;
create trigger create_owner_profile_after_signup
after insert on auth.users
for each row execute function public.create_owner_profile_from_signup();

-- Public order tracking returns only customer-facing details for one exact code.
create or replace function public.lookup_order_status(tracking_code text)
returns table (
  order_code text,
  status text,
  outlet text,
  fulfilment text,
  total integer,
  items jsonb,
  created_at timestamptz
)
language sql
security definer
set search_path = ''
as $$
  select o.order_code, o.status, o.outlet, o.fulfilment, o.total, o.items, o.created_at
  from public.orders as o
  where upper(o.order_code) = upper(trim(tracking_code))
  limit 1;
$$;

revoke all on function public.lookup_order_status(text) from public;
grant execute on function public.lookup_order_status(text) to anon, authenticated;

create or replace function public.customer_feedback_summary()
returns table (rating_count bigint, average_rating numeric)
language sql
security definer
set search_path = ''
as $$
  select count(*)::bigint, round(coalesce(avg(f.rating)::numeric, 0), 1)
  from public.customer_feedback as f;
$$;

revoke all on function public.customer_feedback_summary() from public;
grant execute on function public.customer_feedback_summary() to anon, authenticated;

create or replace function public.public_customer_feedback()
returns table (customer_name text, outlet text, rating smallint, message text, created_at timestamptz)
language sql
security definer
set search_path = ''
as $$
  select f.customer_name, f.outlet, f.rating, f.message, f.created_at
  from public.customer_feedback as f
  order by f.created_at desc;
$$;

revoke all on function public.public_customer_feedback() from public;
grant execute on function public.public_customer_feedback() to anon, authenticated;
