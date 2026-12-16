-- Run this once in Supabase SQL Editor for an existing Kaka Rajwadi project.
-- It lets customers look up only the order they enter and returns no customer name/table number.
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
