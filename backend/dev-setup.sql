-- ===== 0001_app_releases_and_events.sql =====
-- EzMe app releases and update telemetry, in the Lovable Cloud (Supabase) project
-- "EzMe Marketing Backend" (5f041390-5f8c-439b-9bad-1b179e055700). Applied with direct SQL.

-- Every published Mac build. Anyone can read; only publish_release() can write.
CREATE TABLE IF NOT EXISTS public.app_releases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  version text NOT NULL CHECK (length(version) BETWEEN 1 AND 20),
  build integer NOT NULL UNIQUE CHECK (build > 0),
  url text NOT NULL CHECK (url LIKE 'https://%' AND length(url) <= 500),
  sha256 text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  notes text CHECK (notes IS NULL OR length(notes) <= 5000),
  minimum_system_version text NOT NULL DEFAULT '14.0' CHECK (length(minimum_system_version) <= 20),
  channel text NOT NULL DEFAULT 'stable' CHECK (channel IN ('stable', 'beta')),
  published_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.app_releases FROM anon, authenticated;
GRANT SELECT ON public.app_releases TO anon, authenticated;
GRANT ALL ON public.app_releases TO service_role;
DROP POLICY IF EXISTS "Anyone can read releases" ON public.app_releases;
CREATE POLICY "Anyone can read releases" ON public.app_releases FOR SELECT TO anon, authenticated USING (true);

-- Anonymous update events from the app (no user data): checks, installs, failures.
CREATE TABLE IF NOT EXISTS public.app_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event text NOT NULL CHECK (event IN ('update_check', 'update_started', 'update_failed', 'launch')),
  version text CHECK (version IS NULL OR length(version) <= 20),
  build integer,
  target_build integer,
  os_version text CHECK (os_version IS NULL OR length(os_version) <= 40),
  detail text CHECK (detail IS NULL OR length(detail) <= 300),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.app_events FROM anon, authenticated;
GRANT INSERT ON public.app_events TO anon, authenticated;
GRANT ALL ON public.app_events TO service_role;
DROP POLICY IF EXISTS "Apps can log events" ON public.app_events;
CREATE POLICY "Apps can log events" ON public.app_events FOR INSERT TO anon, authenticated
  WITH CHECK (event IN ('update_check', 'update_started', 'update_failed', 'launch'));

-- Release publishing: GitHub Actions calls publish_release() with a token whose SHA-256 is stored here.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
CREATE TABLE IF NOT EXISTS private.release_publishers (
  token_sha256 text PRIMARY KEY,
  label text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION public.publish_release(
  p_token text, p_version text, p_build integer, p_url text, p_sha256 text,
  p_notes text DEFAULT NULL, p_minimum_system_version text DEFAULT '14.0', p_channel text DEFAULT 'stable'
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF p_token IS NULL OR NOT EXISTS (
    SELECT 1 FROM private.release_publishers
    WHERE token_sha256 = encode(pg_catalog.sha256(convert_to(p_token, 'UTF8')), 'hex')
  ) THEN
    RAISE EXCEPTION 'not allowed' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.app_releases (version, build, url, sha256, notes, minimum_system_version, channel)
  VALUES (p_version, p_build, p_url, lower(p_sha256), p_notes, coalesce(p_minimum_system_version, '14.0'), coalesce(p_channel, 'stable'))
  ON CONFLICT (build) DO UPDATE SET version = EXCLUDED.version, url = EXCLUDED.url, sha256 = EXCLUDED.sha256,
    notes = EXCLUDED.notes, minimum_system_version = EXCLUDED.minimum_system_version, channel = EXCLUDED.channel;
END;
$$;
REVOKE ALL ON FUNCTION public.publish_release(text, text, integer, text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.publish_release(text, text, integer, text, text, text, text, text) TO anon, authenticated;

-- The current hand-built release.
INSERT INTO public.app_releases (version, build, url, sha256, notes)
VALUES ('3.38', 168, 'https://ezme.ezyourlife.com/downloads/EzMe-3.38-macOS.zip',
        '907f6151a870ee8f4c4b04fe6d4b2ba70f3cec2cfc271d3ac610db9765e5f9cc', 'First public build.')
ON CONFLICT (build) DO NOTHING;

-- ===== 0002_cloud_workspace.sql =====
-- Per-user cloud workspace for the EzMe Mac app (Google sign-in through Supabase Auth).
-- workspace_files: each user's app data files (shortcuts, collections, records, settings) as text.
-- ezme-media bucket: each user's attachments under <user id>/..., private.

CREATE TABLE IF NOT EXISTS public.workspace_files (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  path text NOT NULL CHECK (path ~ '^[A-Za-z0-9._/-]{1,200}$' AND position('..' in path) = 0),
  content text NOT NULL CHECK (length(content) <= 20000000),
  sha256 text CHECK (sha256 IS NULL OR sha256 ~ '^[0-9a-f]{64}$'),
  device text CHECK (device IS NULL OR length(device) <= 120),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, path)
);
ALTER TABLE public.workspace_files ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workspace_files FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.workspace_files TO authenticated;
GRANT ALL ON public.workspace_files TO service_role;
CREATE POLICY "Own workspace files: read" ON public.workspace_files FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Own workspace files: insert" ON public.workspace_files FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
CREATE POLICY "Own workspace files: update" ON public.workspace_files FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
CREATE POLICY "Own workspace files: delete" ON public.workspace_files FOR DELETE TO authenticated USING (user_id = auth.uid());

INSERT INTO storage.buckets (id, name, public, file_size_limit)
VALUES ('ezme-media', 'ezme-media', false, 524288000)
ON CONFLICT (id) DO NOTHING;

CREATE POLICY "EzMe media: own read" ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'ezme-media' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "EzMe media: own insert" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'ezme-media' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "EzMe media: own update" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'ezme-media' AND (storage.foldername(name))[1] = auth.uid()::text)
  WITH CHECK (bucket_id = 'ezme-media' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "EzMe media: own delete" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'ezme-media' AND (storage.foldername(name))[1] = auth.uid()::text);

-- ===== 0003_subscriptions.sql =====
-- Subscription tiers and billing.
-- Tier values: 'free' | 'pro' | 'teams'
-- Status values: 'active' | 'trial' | 'cancelled' | 'expired'

create table if not exists public.subscriptions (
    id                    uuid primary key default gen_random_uuid(),
    user_id               uuid references auth.users(id) on delete cascade not null,
    tier                  text not null default 'free'
                            check (tier in ('free', 'pro', 'teams')),
    billing_cycle         text check (billing_cycle in ('monthly', 'yearly')),
    status                text not null default 'active'
                            check (status in ('active', 'trial', 'cancelled', 'expired')),
    started_at            timestamptz not null default now(),
    expires_at            timestamptz,
    trial_ends_at         timestamptz,
    stripe_subscription_id text,
    stripe_customer_id    text,
    -- Teams billing
    team_id               uuid,
    team_name             text,
    seats                 int not null default 1,
    -- Credits refresh tracking
    credits_refreshed_at  timestamptz,
    monthly_credits_quota int not null default 50,
    -- Metadata
    created_at            timestamptz not null default now(),
    updated_at            timestamptz not null default now()
);

create unique index if not exists subscriptions_user_id_idx on public.subscriptions (user_id);

-- Teams: member list (user_id → team_id mapping for teams tier)
create table if not exists public.team_members (
    id         uuid primary key default gen_random_uuid(),
    team_id    uuid not null,
    user_id    uuid references auth.users(id) on delete cascade not null,
    role       text not null default 'member' check (role in ('owner', 'admin', 'member')),
    joined_at  timestamptz not null default now(),
    unique(team_id, user_id)
);

-- RLS

alter table public.subscriptions enable row level security;
alter table public.team_members   enable row level security;

create policy "user reads own subscription"
    on public.subscriptions for select
    using (auth.uid() = user_id);

create policy "team member reads team"
    on public.team_members for select
    using (auth.uid() = user_id);

-- Service role can manage everything (Stripe webhook / admin use)

-- Trigger: auto-create a free subscription when a user signs up
create or replace function public.create_free_subscription()
returns trigger language plpgsql security definer as $$
begin
    insert into public.subscriptions (user_id, tier, status, monthly_credits_quota)
    values (new.id, 'free', 'active', 50)
    on conflict (user_id) do nothing;
    return new;
end;
$$;

drop trigger if exists on_auth_user_created_subscription on auth.users;
create trigger on_auth_user_created_subscription
    after insert on auth.users
    for each row execute function public.create_free_subscription();

-- Function: get active tier for a user (safe to call from app via RPC)
create or replace function public.get_my_subscription()
returns json language plpgsql security definer as $$
declare
    sub public.subscriptions%rowtype;
begin
    select * into sub from public.subscriptions
    where user_id = auth.uid()
    limit 1;

    if not found then
        return json_build_object('tier', 'free', 'status', 'active', 'monthly_credits_quota', 50);
    end if;

    -- Expire if past expiry date
    if sub.expires_at is not null and sub.expires_at < now() and sub.status = 'active' then
        update public.subscriptions set status = 'expired', tier = 'free', updated_at = now()
        where id = sub.id;
        sub.status := 'expired';
        sub.tier := 'free';
    end if;

    return row_to_json(sub);
end;
$$;

-- Function: refresh monthly AI credits (called by app on each month turn)
create or replace function public.refresh_monthly_credits(p_user_id uuid, p_grant int)
returns void language plpgsql security definer as $$
begin
    update public.subscriptions
    set credits_refreshed_at = now(), updated_at = now()
    where user_id = p_user_id;
end;
$$;

-- ===== 0004_marketplace.sql =====
-- Template Marketplace: publish, discover and install shortcut/design packs.
-- Model: free packs (anyone) + paid packs (Pro author, 70/30 split).

create table if not exists public.marketplace_packs (
    id            uuid primary key default gen_random_uuid(),
    author_id     uuid references auth.users(id) on delete set null,
    author_name   text not null default 'KeyDo User',
    -- Identity
    title         text not null,
    description   text not null default '',
    -- Classification
    category      text not null default 'general'
                    check (category in ('business', 'sales', 'hr', 'support', 'developer',
                                        'creative', 'personal', 'finance', 'student', 'general')),
    language      text not null default 'en',
    tags          text[] not null default '{}',
    -- The pack
    pack_data     jsonb not null default '{}',
    pack_version  text not null default '1.0',
    -- Pricing
    price_usd     numeric(8,2) not null default 0
                    check (price_usd >= 0 and price_usd <= 999),
    -- Stats
    install_count int not null default 0,
    rating_sum    int not null default 0,
    rating_count  int not null default 0,
    -- Moderation
    is_published  boolean not null default false,
    is_featured   boolean not null default false,
    is_staff_pick boolean not null default false,
    -- Metadata
    cover_url     text,
    created_at    timestamptz not null default now(),
    updated_at    timestamptz not null default now()
);

-- Installs: one row per (user, pack) — idempotent
create table if not exists public.marketplace_installs (
    id           uuid primary key default gen_random_uuid(),
    pack_id      uuid references public.marketplace_packs(id) on delete cascade not null,
    user_id      uuid references auth.users(id) on delete cascade not null,
    installed_at timestamptz not null default now(),
    unique(pack_id, user_id)
);

-- Ratings: one per (user, pack)
create table if not exists public.marketplace_ratings (
    id         uuid primary key default gen_random_uuid(),
    pack_id    uuid references public.marketplace_packs(id) on delete cascade not null,
    user_id    uuid references auth.users(id) on delete cascade not null,
    stars      int not null check (stars between 1 and 5),
    review     text,
    rated_at   timestamptz not null default now(),
    unique(pack_id, user_id)
);

-- Purchases (for paid packs)
create table if not exists public.marketplace_purchases (
    id                 uuid primary key default gen_random_uuid(),
    pack_id            uuid references public.marketplace_packs(id) not null,
    buyer_id           uuid references auth.users(id) not null,
    seller_id          uuid references auth.users(id),
    amount_usd         numeric(8,2) not null,
    platform_cut_usd   numeric(8,2) not null,
    seller_payout_usd  numeric(8,2) not null,
    stripe_payment_id  text,
    purchased_at       timestamptz not null default now(),
    unique(pack_id, buyer_id)
);

-- RLS

alter table public.marketplace_packs      enable row level security;
alter table public.marketplace_installs   enable row level security;
alter table public.marketplace_ratings    enable row level security;
alter table public.marketplace_purchases  enable row level security;

-- Anyone can browse published packs
create policy "public reads published packs"
    on public.marketplace_packs for select
    using (is_published = true);

-- Author can read/update their own packs
create policy "author reads own packs"
    on public.marketplace_packs for select
    using (auth.uid() = author_id);

create policy "author updates own packs"
    on public.marketplace_packs for update
    using (auth.uid() = author_id);

create policy "author inserts packs"
    on public.marketplace_packs for insert
    with check (auth.uid() = author_id);

-- Users can read their own installs
create policy "user reads own installs"
    on public.marketplace_installs for select
    using (auth.uid() = user_id);

create policy "user inserts install"
    on public.marketplace_installs for insert
    with check (auth.uid() = user_id);

-- Users can read/write their own ratings
create policy "user reads own rating"
    on public.marketplace_ratings for select
    using (auth.uid() = user_id);

create policy "user upserts own rating"
    on public.marketplace_ratings for insert
    with check (auth.uid() = user_id);

create policy "user updates own rating"
    on public.marketplace_ratings for update
    using (auth.uid() = user_id);

-- Users can read their own purchases
create policy "user reads own purchases"
    on public.marketplace_purchases for select
    using (auth.uid() = buyer_id);

-- Function: install a pack (increments counter, records install)
create or replace function public.install_marketplace_pack(p_pack_id uuid)
returns void language plpgsql security definer as $$
begin
    insert into public.marketplace_installs (pack_id, user_id)
    values (p_pack_id, auth.uid())
    on conflict (pack_id, user_id) do nothing;

    update public.marketplace_packs
    set install_count = install_count + 1, updated_at = now()
    where id = p_pack_id and is_published = true;
end;
$$;

-- Function: submit or update a rating
create or replace function public.rate_marketplace_pack(p_pack_id uuid, p_stars int, p_review text default null)
returns void language plpgsql security definer as $$
declare
    old_stars int;
begin
    select stars into old_stars from public.marketplace_ratings
    where pack_id = p_pack_id and user_id = auth.uid();

    if found then
        update public.marketplace_ratings
        set stars = p_stars, review = p_review, rated_at = now()
        where pack_id = p_pack_id and user_id = auth.uid();
        update public.marketplace_packs
        set rating_sum = rating_sum - old_stars + p_stars, updated_at = now()
        where id = p_pack_id;
    else
        insert into public.marketplace_ratings (pack_id, user_id, stars, review)
        values (p_pack_id, auth.uid(), p_stars, p_review);
        update public.marketplace_packs
        set rating_sum = rating_sum + p_stars, rating_count = rating_count + 1, updated_at = now()
        where id = p_pack_id;
    end if;
end;
$$;

-- Seed: KeyDo staff picks (free packs)
insert into public.marketplace_packs
    (author_name, title, description, category, language, tags, price_usd, pack_data, is_published, is_featured, is_staff_pick)
values
    ('KeyDo Team', 'Sales Starter Kit', 'Cold outreach, follow-ups, proposals and closing. 20 proven templates used by real sales reps.', 'sales', 'en',
     array['sales', 'email', 'cold-outreach', 'follow-up'], 0,
     '{"type":"shortcuts","items":[{"key":"cold","label":"Cold intro email","body":"Hi {{name}},\n\nI noticed {{company}} is {{observation}}. We help teams like yours {{value_prop}}.\n\nWould a 15-minute call make sense this week?\n\nBest,\n{{from}}"},{"key":"fu1","label":"Follow-up 1","body":"Hi {{name}},\n\nJust checking in on my note from last week. Happy to share a quick case study if useful.\n\n{{from}}"},{"key":"props","label":"Proposal sent","body":"Hi {{name}},\n\nShared the proposal — it covers {{scope}} at {{price}}. Let me know if any questions.\n\n{{from}}"},{"key":"close","label":"Closing nudge","body":"Hi {{name}},\n\nWanted to follow up before {{deadline}}. Happy to adjust scope or timing if needed.\n\n{{from}}"}]}',
     true, true, true),

    ('KeyDo Team', 'Customer Support Essentials', 'Reply templates for the most common support scenarios. Works in Gmail, Freshdesk, Zendesk — anywhere you type.', 'support', 'en',
     array['support', 'customer-service', 'reply'], 0,
     '{"type":"shortcuts","items":[{"key":"thanks","label":"Thank you for writing","body":"Hi {{name}},\n\nThank you for reaching out. I''ve got your message and will get back to you within {{sla}}.\n\nBest,\n{{agent}}"},{"key":"refund","label":"Refund approved","body":"Hi {{name}},\n\nYour refund of {{amount}} has been approved and will reach you within {{days}} business days.\n\nSorry for any inconvenience.\n\n{{agent}}"},{"key":"closed","label":"Ticket closed","body":"Hi {{name}},\n\nI''m closing this ticket as resolved. If anything comes up, just reply and we''ll reopen it.\n\n{{agent}}"}]}',
     true, true, true),

    ('KeyDo Team', 'HR Basics', 'Interview invites, offer confirmations, rejection emails and onboarding messages. For small HR teams.', 'hr', 'en',
     array['hr', 'hiring', 'onboarding'], 0,
     '{"type":"shortcuts","items":[{"key":"invite","label":"Interview invite","body":"Dear {{name}},\n\nWe''d like to invite you for an interview for {{role}} on {{date}} at {{time}}.\n\nPlease confirm if this works.\n\n{{hr}}"},{"key":"offer","label":"Verbal offer","body":"Hi {{name}},\n\nGreat news — we''d like to offer you the {{role}} position. Formal letter follows shortly.\n\n{{hr}}"},{"key":"reject","label":"Rejection (kind)","body":"Dear {{name}},\n\nThank you for your time. After careful review, we won''t be moving forward for {{role}} right now. We''ll keep your profile for future roles.\n\n{{hr}}"}]}',
     true, false, true),

    ('KeyDo Team', 'Developer Shortcuts', 'Git messages, standup templates, bug reports and code review notes. Built for devs who live in Slack and Linear.', 'developer', 'en',
     array['developer', 'git', 'standup', 'code-review'], 0,
     '{"type":"shortcuts","items":[{"key":"stnd","label":"Daily standup","body":"Yesterday: {{yesterday}}\nToday: {{today}}\nBlockers: {{blockers}}"},{"key":"pr","label":"PR description","body":"## What\n{{what}}\n\n## Why\n{{why}}\n\n## How to test\n{{test}}\n\n## Checklist\n- [ ] Tests pass\n- [ ] Docs updated"},{"key":"bug","label":"Bug report","body":"**Bug:** {{title}}\n**Steps:** {{steps}}\n**Expected:** {{expected}}\n**Actual:** {{actual}}\n**Environment:** {{env}}"}]}',
     true, false, true)
on conflict do nothing;

-- ===== 0005_challenges_wall.sql =====
-- 7-day KeyDo challenge: onboarding streak for new users.
-- Wall: community experiences, tips and showcases.

-- Challenge progress: one row per (user, day)
create table if not exists public.challenge_progress (
    id           uuid primary key default gen_random_uuid(),
    user_id      uuid references auth.users(id) on delete cascade not null,
    day          int not null check (day between 1 and 7),
    task_key     text not null,
    completed_at timestamptz not null default now(),
    unique(user_id, day)
);

-- Overall challenge completion (badge earned)
create table if not exists public.challenge_completions (
    id           uuid primary key default gen_random_uuid(),
    user_id      uuid references auth.users(id) on delete cascade not null,
    completed_at timestamptz not null default now(),
    badge_tier   text not null default 'pro',
    unique(user_id)
);

-- KeyDo Wall: community posts
create table if not exists public.wall_posts (
    id           uuid primary key default gen_random_uuid(),
    author_id    uuid references auth.users(id) on delete set null,
    display_name text not null,
    -- Content
    post_type    text not null default 'experience'
                   check (post_type in ('experience', 'tip', 'showcase', 'official')),
    content      text not null,
    shortcut_key text,
    image_url    text,
    -- Engagement
    likes        int not null default 0,
    -- Moderation
    is_approved  boolean not null default false,
    is_featured  boolean not null default false,
    is_keydo_official boolean not null default false,
    language     text not null default 'en',
    -- Metadata
    created_at   timestamptz not null default now(),
    updated_at   timestamptz not null default now()
);

-- Wall post likes (to prevent double-liking)
create table if not exists public.wall_likes (
    id       uuid primary key default gen_random_uuid(),
    post_id  uuid references public.wall_posts(id) on delete cascade not null,
    user_id  uuid references auth.users(id) on delete cascade not null,
    liked_at timestamptz not null default now(),
    unique(post_id, user_id)
);

-- Wall comments
create table if not exists public.wall_comments (
    id                uuid primary key default gen_random_uuid(),
    post_id           uuid references public.wall_posts(id) on delete cascade not null,
    author_id         uuid references auth.users(id) on delete set null,
    display_name      text not null,
    content           text not null,
    is_keydo_official boolean not null default false,
    is_approved       boolean not null default true,
    created_at        timestamptz not null default now()
);

-- RLS

alter table public.challenge_progress     enable row level security;
alter table public.challenge_completions  enable row level security;
alter table public.wall_posts             enable row level security;
alter table public.wall_likes             enable row level security;
alter table public.wall_comments          enable row level security;

-- Challenge: user reads/writes own progress
create policy "user reads own challenge"
    on public.challenge_progress for select
    using (auth.uid() = user_id);

create policy "user inserts challenge step"
    on public.challenge_progress for insert
    with check (auth.uid() = user_id);

create policy "user reads own completion"
    on public.challenge_completions for select
    using (auth.uid() = user_id);

create policy "user inserts completion"
    on public.challenge_completions for insert
    with check (auth.uid() = user_id);

-- Wall: anyone can read approved posts
create policy "public reads approved wall posts"
    on public.wall_posts for select
    using (is_approved = true);

create policy "user inserts wall post"
    on public.wall_posts for insert
    with check (auth.uid() = author_id);

create policy "user updates own post"
    on public.wall_posts for update
    using (auth.uid() = author_id);

create policy "public reads wall comments"
    on public.wall_comments for select
    using (is_approved = true);

create policy "user inserts comment"
    on public.wall_comments for insert
    with check (auth.uid() = author_id);

create policy "user reads own like"
    on public.wall_likes for select
    using (auth.uid() = user_id);

create policy "user inserts like"
    on public.wall_likes for insert
    with check (auth.uid() = user_id);

-- Function: complete a challenge day
create or replace function public.complete_challenge_day(p_day int, p_task_key text)
returns boolean language plpgsql security definer as $$
declare
    total int;
begin
    insert into public.challenge_progress (user_id, day, task_key)
    values (auth.uid(), p_day, p_task_key)
    on conflict (user_id, day) do nothing;

    select count(*) into total from public.challenge_progress
    where user_id = auth.uid();

    if total >= 7 then
        insert into public.challenge_completions (user_id)
        values (auth.uid())
        on conflict (user_id) do nothing;
        return true; -- badge earned
    end if;
    return false;
end;
$$;

-- Function: like a wall post
create or replace function public.like_wall_post(p_post_id uuid)
returns void language plpgsql security definer as $$
begin
    insert into public.wall_likes (post_id, user_id)
    values (p_post_id, auth.uid())
    on conflict (post_id, user_id) do nothing;

    update public.wall_posts
    set likes = likes + 1, updated_at = now()
    where id = p_post_id;
end;
$$;

-- Seed: KeyDo official wall posts to seed the wall
insert into public.wall_posts
    (display_name, post_type, content, shortcut_key, is_approved, is_featured, is_keydo_official, language)
values
    ('KeyDo Team', 'official',
     'Welcome to the KeyDo Wall! 🎉 Share how you use shortcuts, your favourite time-saving trick, or just say hello. The best posts get featured.',
     null, true, true, true, 'en'),

    ('KeyDo Team', 'tip',
     'Pro tip: use \inv to open your invoice template, then just type the client name and amount. Done in 10 seconds. No Excel, no Word.',
     'inv', true, true, true, 'en'),

    ('KeyDo Team', 'tip',
     'Save your email signature once as \sig — then it''s always three keystrokes away, in Gmail, Outlook, anywhere on your Mac.',
     'sig', true, true, true, 'en'),

    ('KeyDo Team', 'official',
     'Did you know WishStudio can send personalised birthday cards to clients in seconds? Type hbd-ClientName and you''re done. Try it.',
     null, true, false, true, 'en')
on conflict do nothing;

-- ===== 0006_admin_roles_creators.sql =====
-- KeyDo: Admin roles, creator profiles, ecosystem partners
-- Run: 2026-11-25

-- Add creator flag to subscriptions
ALTER TABLE public.subscriptions
  ADD COLUMN IF NOT EXISTS is_creator boolean NOT NULL DEFAULT false;

-- Admin roles table
CREATE TABLE IF NOT EXISTS public.admin_roles (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  role       text NOT NULL CHECK (role IN ('super_admin','admin','creator','eco_partner','developer','publisher')),
  granted_by uuid REFERENCES auth.users(id),
  granted_at timestamptz NOT NULL DEFAULT now(),
  notes      text,
  UNIQUE(user_id, role)
);

-- Creator profiles
CREATE TABLE IF NOT EXISTS public.creator_profiles (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL UNIQUE,
  display_name    text NOT NULL,
  bio             text,
  avatar_url      text,
  website         text,
  twitter         text,
  packs_published int NOT NULL DEFAULT 0,
  total_installs  int NOT NULL DEFAULT 0,
  total_earnings  numeric(10,2) NOT NULL DEFAULT 0,
  is_verified     boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

-- Ecosystem partners
CREATE TABLE IF NOT EXISTS public.ecosystem_partners (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  company_name  text NOT NULL,
  contact_email text NOT NULL,
  partner_type  text NOT NULL CHECK (partner_type IN ('reseller','integration','enterprise','api_consumer')),
  api_key       text UNIQUE DEFAULT encode(gen_random_bytes(32),'hex'),
  is_active     boolean NOT NULL DEFAULT true,
  notes         text,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Seed: backfill founding team (all existing users)
UPDATE public.subscriptions
  SET is_creator = true
  WHERE user_id IN (SELECT id FROM auth.users);

INSERT INTO public.admin_roles (user_id, role, notes)
  SELECT id, 'super_admin', 'Founding team — granted at launch'
  FROM auth.users
  ON CONFLICT (user_id, role) DO NOTHING;

INSERT INTO public.admin_roles (user_id, role, notes)
  SELECT id, 'creator', 'Founding creator — 3000 credits/month'
  FROM auth.users
  ON CONFLICT (user_id, role) DO NOTHING;

INSERT INTO public.creator_profiles (user_id, display_name, is_verified)
  SELECT id, initcap(split_part(email, '@', 1)), true
  FROM auth.users
  ON CONFLICT (user_id) DO NOTHING;

