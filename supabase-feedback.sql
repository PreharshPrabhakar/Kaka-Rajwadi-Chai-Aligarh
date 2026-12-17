-- Run this once in Supabase SQL Editor for an existing Kaka Rajwadi project.
-- Public customer review RPC exposes submitted review fields; owner table access remains outlet-scoped by RLS.
create table if not exists public.customer_feedback (
  id uuid primary key default gen_random_uuid(),
  outlet text not null default 'Unassigned' check (outlet in ('Gandhi Park', 'Sootmil', 'Unassigned')),
  customer_name text not null check (char_length(trim(customer_name)) between 1 and 80),
  rating smallint not null check (rating between 1 and 5),
  message text not null default '' check (char_length(message) <= 500),
  created_at timestamptz not null default now()
);

alter table public.customer_feedback add column if not exists outlet text not null default 'Unassigned' check (outlet in ('Gandhi Park', 'Sootmil', 'Unassigned'));
alter table public.customer_feedback enable row level security;
revoke all on public.customer_feedback from anon, authenticated;
grant insert on public.customer_feedback to anon, authenticated;
grant select on public.customer_feedback to authenticated;

drop policy if exists "customers can submit feedback" on public.customer_feedback;
create policy "customers can submit feedback"
on public.customer_feedback for insert to anon, authenticated
with check (
  outlet in ('Gandhi Park', 'Sootmil')
  and
  char_length(trim(customer_name)) between 1 and 80
  and rating between 1 and 5
  and char_length(message) <= 500
);

drop policy if exists "owners can read feedback from their outlet" on public.customer_feedback;
create policy "owners can read feedback from their outlet"
on public.customer_feedback for select to authenticated
using (
  exists (
    select 1 from public.owner_profiles p
    where p.user_id = (select auth.uid()) and p.outlet = customer_feedback.outlet
  )
);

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
