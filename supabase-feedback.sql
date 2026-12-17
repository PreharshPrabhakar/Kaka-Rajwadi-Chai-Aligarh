-- Run this once in Supabase SQL Editor for an existing Kaka Rajwadi project.
-- Feedback can be submitted publicly; the website exposes only count and average rating.
create table if not exists public.customer_feedback (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null check (char_length(trim(customer_name)) between 1 and 80),
  rating smallint not null check (rating between 1 and 5),
  message text not null default '' check (char_length(message) <= 500),
  created_at timestamptz not null default now()
);

alter table public.customer_feedback enable row level security;
revoke all on public.customer_feedback from anon, authenticated;
grant insert on public.customer_feedback to anon, authenticated;

drop policy if exists "customers can submit feedback" on public.customer_feedback;
create policy "customers can submit feedback"
on public.customer_feedback for insert to anon, authenticated
with check (
  char_length(trim(customer_name)) between 1 and 80
  and rating between 1 and 5
  and char_length(message) <= 500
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
