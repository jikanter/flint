# Phase 32: Revenue & Growth

**Goal:** Establish functioning revenue streams and organic growth mechanics.

**Dependencies:** Phase 30 (safety before public launch)

---

## 32A: Infrastructure for Growth

### 32A.1: Durable job queue (Oban)

**Deps:** `{:oban, "~> 2.17"}` in `mix.exs`

**Create:**
- `priv/repo/migrations/TIMESTAMP_add_oban_jobs_table.exs` — `Oban.Migration.up()`
- `lib/chat_app/workers/` — directory for worker modules

**Modify:**
- `config/config.exs` — add `config :chat_app, Oban, repo: ChatApp.Repo, queues: [default: 10, mailers: 5, notifications: 10]`
- `config/test.exs` — add `config :chat_app, Oban, testing: :inline`
- `lib/chat_app/application.ex` — add `{Oban, Application.fetch_env!(:chat_app, Oban)}` to supervision tree
- `lib/chat_app/chat/link_preview_fetcher.ex` — convert from `Task.Supervisor` to Oban worker

**Done when:**
- [ ] Oban runs and processes jobs from the database
- [ ] Link preview fetching uses Oban worker with retries
- [ ] Failed jobs are retried with backoff
- [ ] `Oban.drain_queue/1` works in tests
- [ ] Dashboard: `mix oban.status` shows queues

---

### 32A.2: Production email delivery

**Deps:** Production Swoosh adapter (e.g., `{:swoosh, "~> 1.16"}` already present; add `{:req, "~> 0.4"}` if using API-based adapter)

**Modify:**
- `config/runtime.exs` — configure Swoosh adapter from env vars: `MAIL_ADAPTER` (ses/postmark/resend), `MAIL_API_KEY`, `MAIL_FROM`
- `lib/chat_app/accounts/user_notifier.ex` — ensure all emails use consistent sender, reply-to; add templates for: password reset, email verification, digest, report notification

**Create:**
- `lib/chat_app/workers/email_worker.ex` — Oban worker wrapping `Mailer.deliver/1` for async delivery with retries

**Done when:**
- [ ] Magic link emails deliver in production (not just dev mailbox)
- [ ] Email worker retries on transient failures
- [ ] Sender domain verified with provider
- [ ] Test: `email_worker_test.exs` verifies job creation and execution

---

### 32A.3: Cloud file storage (S3)

**Deps:** `{:ex_aws, "~> 2.5"}, {:ex_aws_s3, "~> 2.5"}, {:sweet_xml, "~> 0.7"}` in `mix.exs`

**Create:**
- `lib/chat_app/storage.ex` — module: `upload/2` (key, binary) → `{:ok, url}`, `presigned_url/2` (key, opts) → `{:ok, url}`, `delete/1` (key) → `:ok`; reads bucket/region from config

**Modify:**
- `config/runtime.exs` — S3 config from env: `AWS_BUCKET`, `AWS_REGION`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `CDN_HOST`
- `lib/chat_app_web/live/chat_live.ex` — replace local file writes with `Storage.upload/2`; replace local file URLs with `Storage.presigned_url/2`
- `lib/chat_app_web/live/user_profile_live.ex` — same for avatar uploads

**Done when:**
- [ ] File uploads go to S3 (not local filesystem)
- [ ] Files are served via presigned URLs (or CDN)
- [ ] Avatar uploads use S3
- [ ] Local dev can use MinIO or localstack for S3-compatible testing
- [ ] Existing local files still accessible (migration script optional)

---

### 32A.4: Production deployment

See `docs/plans/2026-02-24-infrastructure-design.md` for full spec.

**Create:**
- `Dockerfile` — multi-stage: build (Elixir + Node for assets) → release (slim runtime)
- `k8s/base/` — Kustomize manifests: Deployment, Service, Ingress, ConfigMap, Secrets
- `.github/workflows/deploy.yml` — build image, push to ECR, apply Kustomize

**Modify:**
- `config/runtime.exs` — all config from env vars, `PHX_HOST`, `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_SERVER=true`
- `lib/chat_app_web/endpoint.ex` — health check route at `/healthz`

**Done when:**
- [ ] `docker build` produces working image
- [ ] `mix release` starts and serves traffic
- [ ] Health check returns 200
- [ ] GitHub Actions pipeline builds and deploys on push to main

---

### 32A.5: Web Push notifications

**Deps:** `{:web_push, "~> 0.4"}` in `mix.exs`

**Schema:** `push_subscriptions` table
- `id` bigserial PK
- `user_id` references `users(id)` ON DELETE CASCADE
- `endpoint` string NOT NULL
- `keys_auth` string NOT NULL
- `keys_p256dh` string NOT NULL
- unique index on `[:user_id, :endpoint]`
- timestamps

**Create:**
- `lib/chat_app/chat/push_subscription.ex` — Ecto schema
- `assets/js/service-worker.js` — register SW, handle push events, show notification
- `lib/chat_app/workers/push_worker.ex` — Oban worker: sends web push to user's subscriptions
- `priv/repo/migrations/TIMESTAMP_create_push_subscriptions.exs`

**Modify:**
- `config/runtime.exs` — VAPID keys from env: `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`
- `lib/chat_app_web/live/chat_live.ex` — push event to subscribe on load; save subscription endpoint via `handle_event`; enqueue PushWorker on DM/mention/reply

**Done when:**
- [ ] Browser prompts for notification permission
- [ ] Subscription stored in database
- [ ] Push notification arrives when user receives DM, @mention, or reply while tab is closed
- [ ] Respects per-channel notification settings (from Phase 31B.8)
- [ ] Clicking notification opens relevant channel

---

## 32B: Subscription & Payments

### 32B.6: Complete Stripe checkout flow

**Schema:** Fields on `users` table
- `stripe_customer_id` string
- `subscription_status` string default `"free"` (`free` / `active` / `past_due` / `canceled`)
- `subscription_plan` string (nullable — `"pro_monthly"` / `"pro_yearly"`)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add fields to schema
- `lib/chat_app/billing.ex` — add `create_checkout_session/2` (user, plan → Stripe Checkout Session URL), `create_customer_portal/1` (user → Portal URL); add `handle_webhook/2` for events: `checkout.session.completed`, `invoice.paid`, `customer.subscription.updated`, `customer.subscription.deleted`
- `lib/chat_app_web/controllers/stripe_webhook_controller.ex` — route new events to `Billing.handle_webhook/2`
- `priv/repo/migrations/TIMESTAMP_add_stripe_fields_to_users.exs`

**Create:**
- `lib/chat_app_web/live/subscription_live.ex` — pricing page with plan comparison; checkout button redirects to Stripe; portal button for existing subscribers

**Done when:**
- [ ] User can visit pricing page and select a plan
- [ ] Checkout redirects to Stripe Checkout Session
- [ ] Successful payment sets `subscription_status: "active"` via webhook
- [ ] User can manage subscription (cancel, upgrade) via Stripe Customer Portal
- [ ] Cancellation sets status to `"canceled"` via webhook
- [ ] Test: webhook handler tests with mock payloads

---

### 32B.7: Platform subscription tiers (Flint Pro)

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — upload handler: check `Accounts.has_pro?(user)` for 50MB limit (vs 8MB free)
- `lib/chat_app/chat.ex` — `create_custom_emoji/3`: count check — Pro unlimited, free max 50
- `lib/chat_app_web/live/chat_live.html.heex` — Pro badge next to username in member list and profile popover
- `lib/chat_app_web/live/user_profile_live.ex` — Pro users can upload profile banner

**Done when:**
- [ ] Free users limited to 8MB uploads; Pro users get 50MB
- [ ] Free servers limited to 50 custom emoji; Pro unlimited
- [ ] Pro badge visible in member list and profile
- [ ] Pro users can set profile banner

---

### 32B.8: Feature gating

**Create:**
- `lib/chat_app/feature_gate.ex` — `has_pro?/1` (user), `upload_limit/1` (returns bytes), `emoji_limit/1` (returns count or `:unlimited`); soft gate: `upgrade_prompt/1` returns prompt text for feature

**Modify:**
- All gated callsites (upload, emoji, banner) use `FeatureGate` functions instead of hardcoded values

**Done when:**
- [ ] All premium feature limits centralized in `FeatureGate`
- [ ] Blocked actions show soft upgrade prompt ("Upgrade to Flint Pro for...")
- [ ] Changing subscription status immediately updates gates

---

### 32B.9: Creator subscription tiers

**Schema:** `creator_tiers` table + `server_subscriptions` table
- `creator_tiers`: `id`, `server_id` references `servers`, `name` string, `price_cents` integer, `stripe_price_id` string, `description` text, `position` integer, timestamps
- `server_subscriptions`: `id`, `user_id` references `users`, `server_id` references `servers`, `tier_id` references `creator_tiers`, `stripe_subscription_id` string, `status` string, timestamps

**Create:**
- `lib/chat_app/billing/creator_tier.ex` — Ecto schema
- `lib/chat_app/billing/server_subscription.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_creator_tiers_and_subscriptions.exs`

**Modify:**
- `lib/chat_app/billing.ex` — `create_creator_tier/2`, `subscribe_to_server/3` (creates Stripe subscription via Connect with 90/10 split), webhook handlers for creator subscription events
- `lib/chat_app_web/live/chat_live.html.heex` — tier management in server settings (owner only); subscriber checkout flow; subscriber role auto-assignment
- `lib/chat_app/chat.ex` — gated channels: channels with `subscriber_only` flag only visible to subscribers

**Done when:**
- [ ] Server owner can create subscription tiers with prices
- [ ] Users can subscribe to a server's tier via Stripe
- [ ] Creator receives 90%, platform 10%
- [ ] Subscriber role auto-assigned on payment
- [ ] Subscriber-only channels visible only to active subscribers

---

## 32C: Growth Mechanics

### 32C.10: User onboarding flow

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — detect first login (user has no memberships); show onboarding modal
- `lib/chat_app_web/live/chat_live.html.heex` — onboarding modal: step 1 (display name + avatar), step 2 (create server from template OR enter invite code), step 3 (guided tour tooltips)

**Create:**
- Server templates: seed data for Gaming, Study Group, Creator Community (pre-configured channels + categories + roles)

**Done when:**
- [ ] New user with no servers sees onboarding modal on first `/chat` visit
- [ ] Can set display name and upload avatar
- [ ] Can create server from template or join via invite
- [ ] Templates create appropriate channels and roles
- [ ] Onboarding only shows once

---

### 32C.11: Server discovery directory

**Schema:** Fields on `servers` table
- `discoverable` boolean default false
- `category` string (nullable — `gaming`, `education`, `creator`, `community`, `technology`, `other`)
- `description` text (max 500 chars)

**Create:**
- `lib/chat_app_web/live/discovery_live.ex` — public page: category filter, search by name/description, sort by member count; server cards (icon, name, description, member count, online count); "Join" button
- `priv/repo/migrations/TIMESTAMP_add_discovery_fields_to_servers.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `list_discoverable_servers/1` (filters, pagination, sorted by member count)
- `lib/chat_app_web/router.ex` — add `/discover` route
- `lib/chat_app_web/live/chat_live.html.heex` — "Discover" toggle in server settings

**Done when:**
- [ ] Server owner can opt into discovery with category and description
- [ ] `/discover` page shows discoverable servers
- [ ] Category filter and search work
- [ ] "Join" button adds user to server
- [ ] Non-discoverable servers do not appear

---

### 32C.12: Email notification digests

**Create:**
- `lib/chat_app/workers/digest_worker.ex` — Oban cron worker (daily at 9am UTC): for each user with `email_digest != "off"` and unread content, compose and send digest email

**Schema:** `email_digest` field on `users` (default `"off"`, values: `off` / `daily` / `weekly`)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add field
- `lib/chat_app/accounts/user_notifier.ex` — add `deliver_digest/2` email template (unread DMs, mentions, server activity summary)
- `config/config.exs` — Oban crontab: `{"0 9 * * *", ChatApp.Workers.DigestWorker}`
- `priv/repo/migrations/TIMESTAMP_add_email_digest_to_users.exs`

**Done when:**
- [ ] Users can set digest preference in settings (off/daily/weekly)
- [ ] Daily digest sent at 9am UTC to users with unread content
- [ ] Digest includes unread DMs count, mention count, top active servers
- [ ] Unsubscribe link in email sets preference to "off"
- [ ] No email sent if user has no unread content

---

### 32C.13: Invite tracking & analytics

**Schema:** Fields on `servers` table's invite + `invited_via` on `memberships`
- Migration: add `uses_count` integer default 0, `created_by_id` references `users(id)`, `expires_at` utc_datetime, `max_uses` integer to servers (invite fields) — or if invites are a separate table, add there
- Migration: add `invited_via` string to `memberships`

**Modify:**
- `lib/chat_app/chat.ex` — track invite usage on join (increment `uses_count`, set `invited_via` on membership); support invite expiry and max uses
- `lib/chat_app_web/live/invite_live.ex` — check expiry/max_uses before allowing join
- `lib/chat_app_web/live/chat_live.html.heex` — invite analytics panel in server settings (which codes are active, usage counts, top inviters)

**Done when:**
- [ ] Invite codes track usage count
- [ ] Expired or max-used invites are rejected
- [ ] Server settings show invite analytics
- [ ] Each membership records which invite code was used

---

### 32C.14: Server insights dashboard

**Schema:** `server_insights` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `date` date NOT NULL
- `active_users` integer
- `messages_sent` integer
- `members_joined` integer
- `members_left` integer
- unique index on `[:server_id, :date]`
- timestamps

**Create:**
- `lib/chat_app/chat/server_insight.ex` — Ecto schema
- `lib/chat_app/workers/insights_worker.ex` — Oban cron worker (daily midnight): aggregate previous day's metrics per server
- `priv/repo/migrations/TIMESTAMP_create_server_insights.exs`

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — "Insights" tab in server settings (owner/admin): line charts for messages/day, member growth, active users; top channels by activity; peak hours

**Done when:**
- [ ] Daily metrics snapshot runs automatically
- [ ] Server settings shows insights dashboard with charts
- [ ] DAU, messages/day, member growth visible
- [ ] Data retained for at least 90 days

---

### 32C.15: Referral system

**Schema:** `referrals` table
- `id` bigserial PK
- `referrer_id` references `users(id)`
- `referred_id` references `users(id)`
- `status` string (`pending` / `activated`)
- `credit_applied` boolean default false
- unique index on `[:referred_id]` (one referrer per user)
- timestamps

**Create:**
- `lib/chat_app/accounts/referral.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_referrals.exs`

**Modify:**
- `lib/chat_app/accounts.ex` — `generate_referral_code/1`, `apply_referral/2`, `activate_referral/1` (called after referred user sends first message)
- `lib/chat_app_web/controllers/user_registration_controller.ex` — accept `?ref=CODE` query param; store referrer
- User settings: referral dashboard (code, share link, count of successful referrals)

**Done when:**
- [ ] Each user has a unique referral code/link
- [ ] Signing up with referral link tracks the referrer
- [ ] Referral activates after referred user sends first message
- [ ] Referrer receives credit (e.g., 1 week Pro free)

---

### 32C.16: Database read replicas / caching

**Modify:**
- `lib/chat_app/repo.ex` — configure read replica via `Ecto.Repo` `:read_only` option or separate `ReadRepo`
- Hot paths (presence counts, unread counts) cached in ETS with TTL

**Done when:**
- [ ] Read-heavy queries can be routed to replica
- [ ] Presence counts served from cache
- [ ] Cache invalidation on relevant writes
