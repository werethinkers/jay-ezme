-- Grant the Pro tier to work.abhijayjain@gmail.com (no expiry, Pro credit quota of 200 a month).
-- Needs the account to exist already (sign up once in KeyDo with this email). Safe to run again.
insert into public.subscriptions (user_id, tier, status, billing_cycle, expires_at, monthly_credits_quota)
select id, 'pro', 'active', 'yearly', null, 200
from auth.users
where lower(email) = 'work.abhijayjain@gmail.com'
on conflict (user_id) do update
    set tier = 'pro',
        status = 'active',
        expires_at = null,
        monthly_credits_quota = 200,
        updated_at = now();

-- Check:
-- select u.email, s.tier, s.status, s.expires_at, s.monthly_credits_quota
-- from public.subscriptions s join auth.users u on u.id = s.user_id
-- where lower(u.email) = 'work.abhijayjain@gmail.com';
