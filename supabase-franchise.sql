-- Franchise portal schema and outlet-owner approval workflow.
-- Run after the existing Supabase setup and feedback SQL.

create table if not exists public.outlets (
  name text primary key check (char_length(trim(name)) between 2 and 80),
  address text not null default '',
  is_active boolean not null default true,
  is_deleted boolean not null default false,
  created_at timestamptz not null default now()
);

insert into public.outlets(name,address) values
  ('Gandhi Park','Aligarh, Uttar Pradesh'),
  ('Sootmil','Aligarh, Uttar Pradesh')
on conflict (name) do nothing;
alter table public.outlets add column if not exists is_deleted boolean not null default false;

create table if not exists public.franchise_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.is_franchise_admin()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists(
    select 1 from public.franchise_admins a
    where a.user_id = coalesce(
        (select auth.uid()),
        nullif(current_setting('request.jwt.claim.sub', true), '')::uuid,
        nullif((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'), '')::uuid
      )
      or exists (
        select 1 from auth.users u
        where u.id = a.user_id
          and lower(u.email) = lower(coalesce(
            (select auth.jwt() ->> 'email'),
            nullif(current_setting('request.jwt.claim.email', true), ''),
            nullif((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'email'), '')
          ))
      )
    )
  );
$$;
revoke all on function public.is_franchise_admin() from public;
grant execute on function public.is_franchise_admin() to anon,authenticated;

alter table public.owner_profiles add column if not exists approval_status text not null default 'approved';
alter table public.owner_profiles add column if not exists login_id text;
alter table public.owner_profiles add column if not exists owner_name text not null default '';
alter table public.owner_profiles add column if not exists owner_phone text not null default '';
alter table public.owner_profiles drop constraint if exists owner_profiles_outlet_check;
alter table public.orders drop constraint if exists orders_outlet_check;
alter table public.customer_feedback drop constraint if exists customer_feedback_outlet_check;
alter table public.owner_profiles drop constraint if exists owner_profiles_approval_status_check;
alter table public.owner_profiles add constraint owner_profiles_approval_status_check check (approval_status in ('pending','approved','declined','restricted'));
update public.owner_profiles p set login_id = u.email, owner_name = coalesce(nullif(u.raw_user_meta_data ->> 'owner_name',''),p.owner_name), owner_phone = coalesce(nullif(u.raw_user_meta_data ->> 'owner_phone',''),p.owner_phone) from auth.users u where p.user_id = u.id and (p.login_id is null or p.owner_name = '' or p.owner_phone = '');
create unique index if not exists owner_profiles_login_id_lower_key on public.owner_profiles (lower(login_id)) where login_id is not null;

create table if not exists public.menu_items (
  id uuid primary key default gen_random_uuid(),
  name_en text not null unique,
  name_hi text not null default '',
  category text not null check (category in ('chai','snacks')),
  price integer not null check (price >= 0),
  description text not null default '',
  is_active boolean not null default true,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

insert into public.menu_items(name_en,name_hi,category,price,description,sort_order) values
  ('Rajwadi Chai','राजवाड़ी चाय','chai',10,'Khaas masalon ke saath classic chai',1),
  ('Kulhad Chai','कुल्हड़ चाय','chai',15,'Mitti ki khushboo, chai ka apnapan',2),
  ('Coffee','कॉफी','chai',20,'Garam aur creamy coffee',3),
  ('Kulhad Coffee','कुल्हड़ कॉफी','chai',25,'Kulhad mein coffee ka maza',4),
  ('Kesar Ubalta','केसर उबालता','chai',20,'Kesar ke swaad wali special chai',5),
  ('Kulhad Ubalta','कुल्हड़ उबालता','snacks',25,'Garam special kulhad chai',6),
  ('English Poha','इंग्लिश पोहा','snacks',20,'Halka-phulka chatpata snack',7),
  ('Bun Maska','बन मस्का','snacks',20,'Soft bun, buttery bite',8),
  ('Bun Maska Pineapple','बन मस्का पाइनएप्पल','snacks',30,'Pineapple ke saath special bun',9),
  ('Bun Maska Chocolate','बन मस्का चॉकलेट','snacks',30,'Meetha chocolate bun',10)
on conflict (name_en) do nothing;

alter table public.outlets enable row level security;
alter table public.franchise_admins enable row level security;
alter table public.menu_items enable row level security;

grant select on public.outlets to anon,authenticated;
grant insert,update on public.outlets to authenticated;
grant select on public.franchise_admins to authenticated;
grant select on public.menu_items to anon,authenticated;
grant insert,update,delete on public.menu_items to authenticated;
grant update (approval_status) on public.owner_profiles to authenticated;
grant select on public.owner_profiles to authenticated;
grant select on public.orders to authenticated;

drop policy if exists "public can see active outlets" on public.outlets;
create policy "public can see active outlets" on public.outlets for select to anon,authenticated using ((is_active and not is_deleted) or public.is_franchise_admin());
drop policy if exists "franchise admins manage outlets" on public.outlets;
create policy "franchise admins manage outlets" on public.outlets for all to authenticated using (public.is_franchise_admin()) with check (public.is_franchise_admin());
drop policy if exists "users can see their own admin membership" on public.franchise_admins;
create policy "users can see their own admin membership" on public.franchise_admins for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "public can see active menu items" on public.menu_items;
create policy "public can see active menu items" on public.menu_items for select to anon,authenticated using (is_active or public.is_franchise_admin());
drop policy if exists "franchise admins manage menu items" on public.menu_items;
create policy "franchise admins manage menu items" on public.menu_items for all to authenticated using (public.is_franchise_admin()) with check (public.is_franchise_admin());

create or replace function public.delete_franchise_outlet(outlet_name text)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if not public.is_franchise_admin() then
    raise exception using errcode = '42501', message = 'Franchise admin access required';
  end if;
  if not exists(select 1 from public.outlets o where o.name = outlet_name) then raise exception 'Outlet not found'; end if;
  delete from auth.users u using public.owner_profiles p where p.user_id = u.id and p.outlet = outlet_name;
  update public.outlets set is_active = false, is_deleted = true where name = outlet_name;
end;
$$;
revoke all on function public.delete_franchise_outlet(text) from public;
grant execute on function public.delete_franchise_outlet(text) to authenticated;

create or replace function public.set_franchise_owner_approval(owner_user_id uuid, new_status text)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if not public.is_franchise_admin() then
    raise exception using errcode = '42501', message = 'Franchise admin access required';
  end if;
  if new_status is null or new_status not in ('approved','declined','restricted') then
    raise exception using errcode = '22023', message = 'Choose approved, declined, or restricted';
  end if;
  update public.owner_profiles p
  set approval_status = new_status
  where p.user_id = owner_user_id;
  if not found then raise exception 'Owner account not found'; end if;
end;
$$;
revoke all on function public.set_franchise_owner_approval(uuid,text) from public;
grant execute on function public.set_franchise_owner_approval(uuid,text) to authenticated;

create or replace function public.update_franchise_owner_details(owner_user_id uuid, display_name text, phone_number text)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if not public.is_franchise_admin() then
    raise exception using errcode = '42501', message = 'Franchise admin access required';
  end if;
  if char_length(trim(coalesce(display_name,''))) not between 1 and 80 or char_length(coalesce(phone_number,'')) > 20 then
    raise exception using errcode = '22023', message = 'Owner name or phone number is invalid';
  end if;
  update public.owner_profiles p
  set owner_name = trim(display_name), owner_phone = trim(coalesce(phone_number,''))
  where p.user_id = owner_user_id;
  if not found then raise exception 'Owner account not found'; end if;
end;
$$;
revoke all on function public.update_franchise_owner_details(uuid,text,text) from public;
grant execute on function public.update_franchise_owner_details(uuid,text,text) to authenticated;

create or replace function public.update_owner_profile_details(display_name text, phone_number text)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare current_owner_id uuid;
begin
  current_owner_id := auth.uid();
  if current_owner_id is null then
    raise exception using errcode = '42501', message = 'Sign in to update owner details';
  end if;
  if char_length(trim(coalesce(display_name,''))) not between 1 and 80 or char_length(coalesce(phone_number,'')) > 20 then
    raise exception using errcode = '22023', message = 'Owner name or phone number is invalid';
  end if;
  update public.owner_profiles p
  set owner_name = trim(display_name), owner_phone = trim(coalesce(phone_number,''))
  where p.user_id = current_owner_id and p.approval_status = 'approved';
  if not found then raise exception 'Approved owner profile not found'; end if;
end;
$$;
revoke all on function public.update_owner_profile_details(text,text) from public;
grant execute on function public.update_owner_profile_details(text,text) to authenticated;

drop policy if exists "franchise admins read all owner profiles" on public.owner_profiles;
create policy "franchise admins read all owner profiles" on public.owner_profiles for select to authenticated using (public.is_franchise_admin());
drop policy if exists "franchise admins approve owners" on public.owner_profiles;
create policy "franchise admins approve owners" on public.owner_profiles for update to authenticated using (public.is_franchise_admin()) with check (public.is_franchise_admin());
drop policy if exists "franchise admins read all orders" on public.orders;
create policy "franchise admins read all orders" on public.orders for select to authenticated using (public.is_franchise_admin());
drop policy if exists "owners can read only their outlet orders" on public.orders;
create policy "owners can read only their outlet orders" on public.orders for select to authenticated using (
  exists(select 1 from public.owner_profiles p where p.user_id = (select auth.uid()) and p.outlet = orders.outlet and p.approval_status = 'approved')
);
drop policy if exists "owners can update status only for their outlet" on public.orders;
create policy "owners can update status only for their outlet" on public.orders for update to authenticated using (
  exists(select 1 from public.owner_profiles p where p.user_id = (select auth.uid()) and p.outlet = orders.outlet and p.approval_status = 'approved')
) with check (
  exists(select 1 from public.owner_profiles p where p.user_id = (select auth.uid()) and p.outlet = orders.outlet and p.approval_status = 'approved')
);
drop policy if exists "franchise admins read all feedback" on public.customer_feedback;
create policy "franchise admins read all feedback" on public.customer_feedback for select to authenticated using (public.is_franchise_admin());
drop policy if exists "owners can read feedback from their outlet" on public.customer_feedback;
create policy "owners can read feedback from their outlet" on public.customer_feedback for select to authenticated using (
  exists(select 1 from public.owner_profiles p where p.user_id = (select auth.uid()) and p.outlet = customer_feedback.outlet and p.approval_status = 'approved')
);

drop policy if exists "customers can submit demo orders" on public.orders;
create policy "customers can submit demo orders" on public.orders for insert to anon,authenticated
with check (
  exists(select 1 from public.outlets o where o.name = outlet and o.is_active)
  and status = 'New'
  and payment_status in ('Paid (Demo)','Not paid')
);
drop policy if exists "customers can submit feedback" on public.customer_feedback;
create policy "customers can submit feedback" on public.customer_feedback for insert to anon,authenticated
with check (
  exists(select 1 from public.outlets o where o.name = outlet and o.is_active)
  and char_length(trim(customer_name)) between 1 and 80
  and rating between 1 and 5
  and char_length(message) <= 500
);

create or replace function public.create_owner_profile_from_signup()
returns trigger language plpgsql security definer
set search_path = ''
as $$
declare selected_outlet text;
begin
  selected_outlet := nullif(trim(new.raw_user_meta_data ->> 'outlet'), '');
  -- Dashboard-created franchise admin users have no outlet metadata. They get
  -- access separately through franchise_admins and do not need an owner profile.
  if selected_outlet is null then
    return new;
  end if;
  if not exists(select 1 from public.outlets o where o.name = selected_outlet and o.is_active) then
    raise exception 'Choose an active Kaka Rajwadi outlet';
  end if;
  insert into public.owner_profiles(user_id, outlet, approval_status, login_id, owner_name, owner_phone)
  values(new.id, selected_outlet, 'pending', new.email, coalesce(new.raw_user_meta_data ->> 'owner_name',''), coalesce(new.raw_user_meta_data ->> 'owner_phone',''));
  return new;
end;
$$;
drop trigger if exists create_owner_profile_after_signup on auth.users;
create trigger create_owner_profile_after_signup after insert on auth.users
for each row execute function public.create_owner_profile_from_signup();

create or replace function public.public_outlet_list()
returns table(name text,address text)
language sql stable security definer set search_path = ''
as $$ select o.name,o.address from public.outlets o where o.is_active and not o.is_deleted order by o.name; $$;
revoke all on function public.public_outlet_list() from public;
grant execute on function public.public_outlet_list() to anon,authenticated;

-- Bootstrap the first franchise administrator manually after creating its Auth user.
-- Replace the email, then run this statement in the SQL Editor:
-- insert into public.franchise_admins(user_id) select id from auth.users where email='YOUR_FRANCHISE_EMAIL' on conflict do nothing;
