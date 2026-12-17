-- After creating the franchise administrator account in Supabase Authentication > Users,
-- replace the email below and run this once in the SQL Editor.
insert into public.franchise_admins(user_id)
select id from auth.users where lower(email) = lower('YOUR_FRANCHISE_EMAIL')
on conflict (user_id) do nothing;
