# Phase 32: Revenue & Growth

*2026-02-28T20:44:03Z by Showboat 0.6.1*
<!-- showboat-id: 1b9eecd1-5e49-4fe4-8e04-c92b4089b0d0 -->

Phase 32 establishes functioning revenue streams and organic growth mechanics. It covers Oban job queue infrastructure, email, storage & web push (32A), Stripe billing with feature gating (32B), and onboarding, discovery & growth loops (32C).

## 32A: Infrastructure for Growth
Oban 2.17 provides durable job queues for email, notifications, media processing, and webhooks. Production deployment via Docker with health checks.

```bash
echo '=== 32A: Infrastructure ===' && ls lib/chat_app/workers/ && echo '' && ls Dockerfile .dockerignore 2>&1
```

```output
=== 32A: Infrastructure ===
digest_worker.ex
email_worker.ex
event_reminder_worker.ex
link_preview_worker.ex
moderation_worker.ex
poll_expiry_worker.ex
stats_aggregation_worker.ex
web_push_worker.ex
webhook_delivery_worker.ex

.dockerignore
Dockerfile
```

## 32B: Stripe Billing & Feature Gating
Complete Stripe checkout flow with subscription management, Flint Pro tiers with feature gating, and creator subscription tiers with 90/10 revenue split.

```bash
echo '=== 32B: Stripe Billing ===' && grep -E 'stripe_customer|subscription_status|subscription_plan' lib/chat_app/accounts/user.ex && echo '' && grep 'def ' lib/chat_app/billing.ex | head -12
```

```output
=== 32B: Stripe Billing ===
    field :stripe_customer_id, :string
    field :subscription_status, :string, default: "free"
    field :subscription_plan, :string
      :stripe_customer_id,
      :subscription_status,
      :subscription_plan,
    |> unique_constraint(:stripe_customer_id)

  def get_stripe_account_by_user(user_id) do
  def get_stripe_account_by_stripe_id(stripe_account_id) do
  def create_connect_account(%User{} = user, opts \\ []) do
  def create_account_link(stripe_account_id, return_url, refresh_url) do
  def create_login_link(stripe_account_id) do
  def refresh_account_status(%StripeAccount{} = stripe_account) do
  def has_active_stripe_account?(user_id) do
  def create_payment_intent(amount_cents, currency, creator_stripe_account_id, opts \\ []) do
  def create_shop_payment_intent(%User{} = user, amount_cents) do
  def get_or_create_customer(%User{} = user) do
  def create_checkout_session(%User{} = user, price_id, opts \\ []) do
  def create_portal_session(%User{} = user) do
```

```bash
echo 'Feature gating:' && grep 'def ' lib/chat_app/feature_gate.ex | head -6 && echo '' && echo 'Creator tiers:' && head -15 lib/chat_app/billing/creator_tier.ex
```

```output
Feature gating:
  def allowed?(%User{} = user, feature) do
  def limit(%User{} = user, key) do
  def check(%User{} = user, feature) do
  def pro?(%User{} = user) do

Creator tiers:
defmodule ChatApp.Billing.CreatorTier do
  use Ecto.Schema
  import Ecto.Changeset

  schema "creator_tiers" do
    field :name, :string
    field :description, :string
    field :price_cents, :integer
    field :currency, :string, default: "usd"
    field :stripe_price_id, :string
    field :position, :integer, default: 0
    field :active, :boolean, default: true

    belongs_to :server, ChatApp.Chat.Server

```

## 32C: Growth Mechanics
User onboarding flow, server discovery directory with categories, email digests via Oban cron, invite tracking & analytics, server insights dashboard, and referral system.

```bash
echo '=== 32C: Growth ===' && echo 'Discovery fields:' && grep -E 'discoverable|category|member_count' lib/chat_app/chat/server.ex | head -4 && echo '' && echo 'Referral:' && grep -E 'referral_code|referred_by' lib/chat_app/accounts/user.ex && echo '' && echo 'Onboarding + digest:' && grep -E 'onboarding|email_digest' lib/chat_app/accounts/user.ex | head -4
```

```output
=== 32C: Growth ===
Discovery fields:
    field :discoverable, :boolean, default: false
    field :category, :string
    field :member_count, :integer, default: 0
      :discoverable,

Referral:
    field :referral_code, :string
    field :referred_by_id, :id

Onboarding + digest:
    field :email_digest, :string, default: "weekly"
    field :onboarding_completed, :boolean, default: false
    |> cast(attrs, [:email_digest])
    |> validate_inclusion(:email_digest, ~w(daily weekly off))
```

## Summary
Phase 32 establishes a complete revenue and growth engine: 9 Oban workers (email, push, digest, stats, webhooks, moderation, polls, events, link previews), Dockerized production deployment, Stripe checkout with subscriptions and customer portal, Flint Pro feature gating, creator subscription tiers with 90/10 split, user onboarding, server discovery directory, email digests, invite tracking, server insights, and referral system.
