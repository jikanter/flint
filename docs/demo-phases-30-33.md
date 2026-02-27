# --title

*2026-02-27T03:49:27Z by Showboat 0.6.1*
<!-- showboat-id: f68303de-d634-450b-b1c3-163c95bf0372 -->

Flint is a full-featured community platform built with Elixir/Phoenix LiveView. Phases 30-33 added Safety & Moderation, Core UX Parity, Revenue & Growth, and Engagement Layer features — totaling 60+ features across 4 major phases. This document demonstrates the implementation with executable proof.

## Phase 30: Safety & Moderation
Rate limiting, user blocking, DM consent, mention spam detection, timeouts/mute, AutoMod keyword/regex filtering, audit logging, user reports, bulk purge, 2FA, NSFW gating, content scanning, anti-raid, and COPPA age gate.

```bash
-c
```

```output
bash: -c: option requires an argument
```

```bash
echo "=== Phase 30: Safety & Moderation Files ===" && echo "" && echo "Moderation context:" && ls lib/chat_app/moderation/ && echo "" && echo "Safety schemas:" && ls lib/chat_app/chat/automod_rule.ex lib/chat_app/chat/audit_log.ex lib/chat_app/chat/timeout.ex lib/chat_app/accounts/blocked_user.ex lib/chat_app/content_scanner.ex 2>/dev/null
```

```output
=== Phase 30: Safety & Moderation Files ===

Moderation context:
audit_log.ex
automod_rule.ex
automod.ex
raid_detector.ex
report.ex
timeout.ex

Safety schemas:
lib/chat_app/accounts/blocked_user.ex
lib/chat_app/content_scanner.ex
```

```bash
echo "2FA fields on User schema:" && grep -E "totp_secret|totp_enabled|backup_codes" lib/chat_app/accounts/user.ex && echo "" && echo "DM policy field:" && grep "dm_policy" lib/chat_app/accounts/user.ex && echo "" && echo "Anti-raid fields on Server:" && grep -E "anti_raid|raid_mode" lib/chat_app/chat/server.ex && echo "" && echo "NSFW + slowmode on Channel:" && grep -E "nsfw|slowmode" lib/chat_app/chat/channel.ex
```

```output
2FA fields on User schema:
    field :totp_secret, :binary, redact: true
    field :totp_enabled, :boolean, default: false
    field :backup_codes, {:array, :string}, default: [], redact: true

DM policy field:
    field :dm_policy, :string, default: "everyone"
    |> cast(attrs, [:username, :about_me, :avatar_url, :dm_policy, :theme])
    |> validate_inclusion(:dm_policy, ~w(everyone server_members nobody))

Anti-raid fields on Server:
    field :anti_raid_enabled, :boolean, default: false
    field :raid_mode_active, :boolean, default: false
    |> cast(attrs, [:name, :icon_url, :anti_raid_enabled, :raid_mode_active, :discoverable, :category, :description, :banner_url, :welcome_config, :rules_text, :onboarding_config])

NSFW + slowmode on Channel:
    field :nsfw, :boolean, default: false
    field :slowmode_seconds, :integer, default: 0
  @slowmode_options [0, 5, 10, 30, 60, 120, 300, 600]
    |> cast(attrs, [:name, :type, :position, :bitrate, :nsfw, :slowmode_seconds, :category_id])
    |> validate_inclusion(:slowmode_seconds, @slowmode_options)
  def slowmode_options, do: @slowmode_options
```

## Phase 31: Core UX Parity
Keyboard shortcuts, quick switcher (Cmd+K), context menus, mark-as-read, channel categories, per-channel permission overrides, slow mode, per-channel notifications, message timestamp grouping, syntax highlighting, spoiler tags, jump-to-reply, full-text search with tsvector, accessibility (ARIA), presence counts, voice activity indicators, thread unread tracking, and dark/light theme toggle.

```bash
echo "=== Phase 31: Core UX Parity ===" && echo "" && echo "Channel categories schema:" && head -15 lib/chat_app/chat/channel_category.ex && echo "" && echo "Channel overrides schema:" && head -15 lib/chat_app/chat/channel_override.ex && echo "" && echo "Channel notification settings:" && head -12 lib/chat_app/chat/channel_notification_setting.ex
```

```output
=== Phase 31: Core UX Parity ===

Channel categories schema:
defmodule ChatApp.Chat.ChannelCategory do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_categories" do
    field :name, :string
    field :position, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server
    has_many :channels, ChatApp.Chat.Channel, foreign_key: :category_id

    timestamps(type: :utc_datetime)
  end

  def changeset(category, attrs) do

Channel overrides schema:
defmodule ChatApp.Chat.ChannelOverride do
  @moduledoc """
  Per-channel permission overrides for roles or individual users.
  Exactly one of role_id or user_id must be set (enforced by DB constraint).
  `allow` and `deny` are permission bitfields — applied as:
    effective = (role_perms & ~deny) | allow
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_overrides" do
    field :allow, :integer, default: 0
    field :deny, :integer, default: 0

    belongs_to :channel, ChatApp.Chat.Channel

Channel notification settings:
defmodule ChatApp.Chat.ChannelNotificationSetting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_notification_settings" do
    field :level, :string, default: "all"

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :channel, ChatApp.Chat.Channel

    timestamps(type: :utc_datetime)
  end
```

```bash
echo "Channel types (text, voice, forum, announcement, stage):" && grep "validate_inclusion.*type" lib/chat_app/chat/channel.ex && echo "" && echo "Thread reads tracking:" && head -12 lib/chat_app/chat/thread_read.ex && echo "" && echo "Search with tsvector:" && grep -A2 "search_vector\|to_tsquery" lib/chat_app/chat.ex | head -12
```

```output
Channel types (text, voice, forum, announcement, stage):
    |> validate_inclusion(:type, ~w(text voice forum announcement stage))

Thread reads tracking:
defmodule ChatApp.Chat.ThreadRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "thread_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :parent_message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

Search with tsvector:
        tsquery = to_tsquery_string(parsed_query)

        from(m in Message,
--
          where: fragment("search_vector @@ to_tsquery('english', ?)", ^tsquery),
          order_by: [desc: m.inserted_at],
          limit: ^limit,
--
  defp to_tsquery_string(query) do
    query
    |> String.split(~r/\s+/, trim: true)
```

## Phase 32: Revenue & Growth
Oban job queue, production email (Swoosh), S3 cloud storage, Docker deployment, web push notifications, Stripe checkout + subscriptions, platform tiers (Flint Pro), feature gating, creator subscription tiers (90/10 split), user onboarding flow, server discovery directory, email digests, invite tracking & analytics, server insights dashboard, referral system.

```bash
echo "=== Phase 32: Revenue & Growth ===" && echo "" && echo "Oban workers:" && ls lib/chat_app/workers/ && echo "" && echo "Billing context (Stripe):" && grep "def " lib/chat_app/billing.ex | head -15 && echo "" && echo "Feature gate module:" && grep "def " lib/chat_app/feature_gate.ex | head -10 && echo "" && echo "Subscription fields on User:" && grep -E "stripe_customer|subscription_status|subscription_plan" lib/chat_app/accounts/user.ex
```

```output
=== Phase 32: Revenue & Growth ===

Oban workers:
digest_worker.ex
email_worker.ex
event_reminder_worker.ex
link_preview_worker.ex
poll_expiry_worker.ex
stats_aggregation_worker.ex
web_push_worker.ex

Billing context (Stripe):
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
  def handle_webhook_event(%Stripe.Event{type: type, data: data}) do
  def create_creator_tier(server_id, attrs) do
  def list_tiers(server_id) do

Feature gate module:
  def allowed?(%User{} = user, feature) do
  def limit(%User{} = user, key) do
  def check(%User{} = user, feature) do
  def pro?(%User{} = user) do

Subscription fields on User:
    field :stripe_customer_id, :string
    field :subscription_status, :string, default: "free"
    field :subscription_plan, :string
    |> cast(attrs, [:stripe_customer_id, :subscription_status, :subscription_plan, :subscription_expires_at])
    |> unique_constraint(:stripe_customer_id)
```

```bash
echo "Discovery & growth:" && echo "" && echo "Server discovery fields:" && grep -E "discoverable|category|member_count|banner_url" lib/chat_app/chat/server.ex | head -6 && echo "" && echo "Referral fields on User:" && grep -E "referral_code|referred_by" lib/chat_app/accounts/user.ex && echo "" && echo "Creator tiers schema:" && head -15 lib/chat_app/billing/creator_tier.ex && echo "" && echo "Docker + deployment:" && ls Dockerfile .dockerignore 2>/dev/null && echo "" && echo "Health endpoint:" && grep "health" lib/chat_app_web/endpoint.ex 2>/dev/null || grep "health" lib/chat_app_web/router.ex 2>/dev/null | head -2
```

```output
Discovery & growth:

Server discovery fields:
    field :discoverable, :boolean, default: false
    field :category, :string
    field :member_count, :integer, default: 0
    field :banner_url, :string
    |> cast(attrs, [:name, :icon_url, :anti_raid_enabled, :raid_mode_active, :discoverable, :category, :description, :banner_url, :welcome_config, :rules_text, :onboarding_config])
    |> validate_inclusion(:category, @categories)

Referral fields on User:
    field :referral_code, :string
    field :referred_by_id, :id

Creator tiers schema:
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


Docker + deployment:
.dockerignore
Dockerfile

Health endpoint:
```

## Phase 33: Engagement Layer
GIF picker (Tenor API + ETS cache), custom status (emoji + expiry), per-server nicknames, polls (single/multi-choice), group DMs, welcome screen config, server rules gate, community onboarding, forum channels, scheduled events with RSVP, user badges, announcement channels, stage channels, sticker packs, soundboard, connected accounts (OAuth), avatar decorations, and shop with Stripe payments.

```bash
echo "=== Phase 33: Engagement Layer ===" && echo "" && echo "--- Wave 1: GIF + Status + Nicknames ---" && echo "GIF Search module:" && grep "def " lib/chat_app/gif_search.ex | head -5 && echo "" && echo "Status fields on User:" && grep -E "status_text|status_emoji|status_expires" lib/chat_app/accounts/user.ex && echo "" && echo "Nickname on Membership:" && grep "nickname" lib/chat_app/chat/membership.ex | head -3
```

```output
=== Phase 33: Engagement Layer ===

--- Wave 1: GIF + Status + Nicknames ---
GIF Search module:
  def init_cache do
  def search(query, limit \\ 20) do
  def trending(limit \\ 20) do

Status fields on User:
    field :status_text, :string
    field :status_emoji, :string
    field :status_expires_at, :utc_datetime
    |> cast(attrs, [:status_text, :status_emoji, :status_expires_at])
    |> validate_length(:status_text, max: 128)
    |> validate_length(:status_emoji, max: 32)

Nickname on Membership:
    field :nickname, :string
    |> cast(attrs, [:role_id, :invited_by_id, :invite_source, :nickname])
    |> validate_length(:nickname, max: 32)
```

```bash
echo "--- Wave 2: Polls + Group DMs ---" && echo "Poll schema:" && head -20 lib/chat_app/chat/poll.ex && echo "" && echo "Group DM functions:" && grep "def.*group" lib/chat_app/direct_messages.ex
```

```output
--- Wave 2: Polls + Group DMs ---
Poll schema:
defmodule ChatApp.Chat.Poll do
  use Ecto.Schema
  import Ecto.Changeset

  schema "polls" do
    field :question, :string
    field :multiple_choice, :boolean, default: false
    field :expires_at, :utc_datetime

    belongs_to :message, ChatApp.Chat.Message
    has_many :options, ChatApp.Chat.PollOption
    has_many :votes, ChatApp.Chat.PollVote

    timestamps(type: :utc_datetime)
  end

  def changeset(poll, attrs) do
    poll
    |> cast(attrs, [:question, :multiple_choice, :expires_at])
    |> validate_required([:question])

Group DM functions:
  def create_group_dm(owner_id, member_ids, name \\ nil) do
  def update_group_dm(conversation, attrs) do
  def add_group_member(conversation, user_id) do
  def remove_group_member(conversation, user_id) do
```

```bash
echo "--- Wave 3: Onboarding ---" && echo "Onboarding module:" && grep "def " lib/chat_app/chat/onboarding.ex && echo "" && echo "Welcome/rules fields on Server:" && grep -E "welcome_config|rules_text|onboarding_config" lib/chat_app/chat/server.ex | head -4 && echo "" && echo "--- Wave 4: Forums + Events ---" && echo "Forum post schema:" && head -16 lib/chat_app/chat/forum_post.ex && echo "" && echo "Event schema:" && head -18 lib/chat_app/chat/event.ex
```

```output
--- Wave 3: Onboarding ---
Onboarding module:
  def needs_onboarding?(server, membership) do
  def needs_rules_acceptance?(server, membership) do
  def accept_rules(membership) do
  def complete_onboarding(membership) do
  def onboarding_steps(server) do

Welcome/rules fields on Server:
    field :welcome_config, :map, default: %{}
    field :rules_text, :string
    field :onboarding_config, :map, default: %{}
    |> cast(attrs, [:name, :icon_url, :anti_raid_enabled, :raid_mode_active, :discoverable, :category, :description, :banner_url, :welcome_config, :rules_text, :onboarding_config])

--- Wave 4: Forums + Events ---
Forum post schema:
defmodule ChatApp.Chat.ForumPost do
  use Ecto.Schema
  import Ecto.Changeset

  schema "forum_posts" do
    field :title, :string
    field :pinned, :boolean, default: false
    field :locked, :boolean, default: false

    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end


Event schema:
defmodule ChatApp.Chat.Event do
  use Ecto.Schema
  import Ecto.Changeset

  schema "events" do
    field :title, :string
    field :description, :string
    field :start_time, :utc_datetime
    field :end_time, :utc_datetime
    field :location, :string
    field :image_url, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :created_by, ChatApp.Accounts.User
    has_many :rsvps, ChatApp.Chat.EventRsvp

    timestamps(type: :utc_datetime)
```

```bash
echo "--- Wave 5: Badges + Announcements ---" && echo "Badge definitions:" && grep "def all" lib/chat_app/accounts/badges.ex -A20 | head -15 && echo "" && echo "Channel follow schema:" && head -14 lib/chat_app/chat/channel_follow.ex && echo "" && echo "--- Wave 6: Stage + Stickers + Soundboard ---" && echo "Stage module:" && grep "def " lib/chat_app/voice/stage.ex && echo "" && echo "Sticker pack:" && head -14 lib/chat_app/chat/sticker_pack.ex
```

```output
--- Wave 5: Badges + Announcements ---
Badge definitions:
  def all, do: @badges

  def get(badge_id), do: Map.get(@badges, badge_id)

  def valid?(badge_id), do: Map.has_key?(@badges, badge_id)

  def badge_ids, do: Map.keys(@badges)
end

Channel follow schema:
defmodule ChatApp.Chat.ChannelFollow do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_follows" do
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(follow, attrs) do
    follow
    |> cast(attrs, [:channel_id, :user_id])

--- Wave 6: Stage + Stickers + Soundboard ---
Stage module:
  def initial_state do
  def enable_stage(state, moderator_id) do
  def disable_stage(state) do
  def add_speaker(state, user_id) do
  def remove_speaker(state, user_id) do
  def raise_hand(state, user_id) do
  def lower_hand(state, user_id) do
  def can_speak?(state, user_id) do

Sticker pack:
defmodule ChatApp.Chat.StickerPack do
  use Ecto.Schema
  import Ecto.Changeset

  schema "sticker_packs" do
    field :name, :string
    field :description, :string
    field :cover_url, :string

    belongs_to :server, ChatApp.Chat.Server
    has_many :stickers, ChatApp.Chat.Sticker

    timestamps(type: :utc_datetime)
  end
```

```bash
echo "--- Wave 7: Connected Accounts + Shop ---" && echo "OAuth providers:" && grep "providers" lib/chat_app/accounts/connected_account.ex && echo "" && echo "Connected account schema:" && head -18 lib/chat_app/accounts/connected_account.ex && echo "" && echo "Shop context functions:" && grep "def " lib/chat_app/shop.ex && echo "" && echo "Avatar decoration on User:" && grep "avatar_decoration" lib/chat_app/accounts/user.ex
```

```output
--- Wave 7: Connected Accounts + Shop ---
OAuth providers:
  @providers ~w(github discord twitch youtube spotify)
    |> validate_inclusion(:provider, @providers)
  def providers, do: @providers

Connected account schema:
defmodule ChatApp.Accounts.ConnectedAccount do
  use Ecto.Schema
  import Ecto.Changeset

  @providers ~w(github discord twitch youtube spotify)

  schema "connected_accounts" do
    field :provider, :string
    field :provider_uid, :string
    field :provider_username, :string
    field :access_token, :string, redact: true
    field :refresh_token, :string, redact: true
    field :token_expires_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

Shop context functions:
  def list_shop_items do
  def get_shop_item!(id), do: Repo.get!(ShopItem, id)
  def create_shop_item(attrs) do
  def list_user_purchases(user_id) do
  def create_purchase(user_id, shop_item_id, amount_cents, stripe_payment_intent_id \\ nil) do
  def user_owns_item?(user_id, shop_item_id) do
  def list_avatar_decorations do
  def get_avatar_decoration!(id), do: Repo.get!(AvatarDecoration, id)
  def user_decorations(user_id) do
  def grant_decoration(user_id, decoration_id) do
  def set_active_decoration(user, decoration_id) do

Avatar decoration on User:
    belongs_to :avatar_decoration, ChatApp.Shop.AvatarDecoration
```

## Verification: Compilation & Test Suite

```bash
cd /Users/admin/Developer/Projects/chat_app && source .envrc 2>/dev/null && mix compile --warnings-as-errors 2>&1 | tail -1
```

```output
Generated chat_app app
```

```bash
cd /Users/admin/Developer/Projects/chat_app && source .envrc 2>/dev/null && mix compile --force --warnings-as-errors 2>&1 | grep -c "Compilation failed" | xargs -I{} sh -c "if [ {} = 0 ]; then echo COMPILE: PASS; else echo COMPILE: FAIL; fi"
```

```output
COMPILE: FAIL
```
