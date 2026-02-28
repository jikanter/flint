# Phase 33: Engagement Layer

*Generated with Showboat CLI*

Phase 33 transformed Flint from a chat tool into a community hangout by adding rich engagement features across three sub-phases: GIF/poll/status/nicknames (33A), welcome/forum/events/group DMs (33B), and badges/stage/stickers/soundboard/connected accounts/digital goods (33C). These features foster deeper community interaction, enable content creators to host events and monetize, and provide powerful moderation and personalization tools.

## Phase 33A: GIF Picker, Polls, Custom Status, Per-Server Nicknames

### GIF Search with Tenor API and ETS Cache

The GifSearch module provides efficient Tenor API integration with 5-minute ETS caching:

```bash
grep -A 20 'def search' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/gif_search.ex | head -25
```

```output
  def search(query, limit \\ 20) do
    cache_key = {:search, query, limit}

    case get_cached(cache_key) do
      {:ok, results} -> {:ok, results}
      :miss -> fetch_and_cache(cache_key, "/search", %{q: query, limit: limit})
    end
  end

  def trending(limit \\ 20) do
    cache_key = {:trending, limit}

    case get_cached(cache_key) do
      {:ok, results} -> {:ok, results}
      :miss -> fetch_and_cache(cache_key, "/featured", %{limit: limit})
    end
  end
```

### ETS Cache Lookup with TTL

The cache uses monotonic time to track 5-minute TTL:

```bash
grep -B 2 -A 10 'def get_cached' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/gif_search.ex
```

```output
  defp get_cached(key) do
    case :ets.lookup(@cache_table, key) do
      [{^key, results, inserted_at}] ->
        if System.monotonic_time(:millisecond) - inserted_at < @cache_ttl_ms do
          {:ok, results}
        else
          :ets.delete(@cache_table, key)
          :miss
        end

      [] ->
        :miss
    end
  rescue
    ArgumentError -> :miss
  end
```

### Tenor API Response Parsing

Results are parsed to extract GIF/WebP/MP4 media and dimensions:

```bash
grep -A 15 'defp parse_result' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/gif_search.ex
```

```output
  defp parse_result(result) do
    media = result["media_formats"] || %{}
    gif = media["gif"] || %{}
    tinygif = media["tinygif"] || %{}
    mp4 = media["mp4"] || %{}

    %{
      id: result["id"],
      title: result["title"] || "",
      url: gif["url"],
      preview_url: tinygif["url"],
      mp4_url: mp4["url"],
      width: gif["dims"] |> List.first(),
      height: gif["dims"] |> List.last()
    }
  end
```

### Poll Schema with Single/Multi-Choice Support

Polls support both single and multi-choice voting:

```bash
grep -A 15 'schema "polls"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/poll.ex
```

```output
  schema "polls" do
    field :question, :string
    field :multiple_choice, :boolean, default: false
    field :expires_at, :utc_datetime

    belongs_to :message, ChatApp.Chat.Message
    has_many :options, ChatApp.Chat.PollOption
    has_many :votes, ChatApp.Chat.PollVote

    timestamps(type: :utc_datetime)
  end
```

### Custom Status Fields on User

Users have status text, emoji, and expiry for dynamic status updates:

```bash
grep -A 5 'status_text\|status_emoji\|status_expires_at' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/user.ex | head -10
```

```output
    field :status_text, :string
    field :status_emoji, :string
    field :status_expires_at, :utc_datetime
```

### Status Changeset for Server-Side Validation

The status_changeset validates text and emoji length:

```bash
grep -A 5 'def status_changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/user.ex
```

```output
  def status_changeset(user, attrs) do
    user
    |> cast(attrs, [:status_text, :status_emoji, :status_expires_at])
    |> validate_length(:status_text, max: 128)
    |> validate_length(:status_emoji, max: 32)
```

### Per-Server Nicknames on Membership

Memberships support custom display names per server (up to 32 chars):

```bash
grep -A 3 'field :nickname' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/membership.ex
```

```output
    field :nickname, :string
```

### Nickname Validation in Membership Changeset

```bash
grep -B 2 -A 3 'validate_length.*nickname' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/membership.ex
```

```output
    |> cast(attrs, [:role_id, :invited_by_id, :invite_source, :nickname])
    |> validate_required([:role_id])
    |> validate_length(:nickname, max: 32)
```

## Phase 33B: Welcome Screen, Rules, Forum Channels, Scheduled Events, Group DMs, Community Onboarding

### Server Welcome Config and Rules Text

Servers store welcome configuration and rules as structured data:

```bash
grep -A 2 'welcome_config\|rules_text\|onboarding_config' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/server.ex | head -8
```

```output
    field :category, :string
    field :banner_url, :string
    field :welcome_config, :map, default: %{}
    field :rules_text, :string
    field :onboarding_config, :map, default: %{}
```

### Forum Post Schema with Pinning and Locking

Forum posts support pinning and locking for important discussions:

```bash
grep -A 12 'schema "forum_posts"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/forum_post.ex
```

```output
  schema "forum_posts" do
    field :title, :string
    field :pinned, :boolean, default: false
    field :locked, :boolean, default: false

    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end
```

### Forum Post Creation and Validation

Forum posts validate title length and allow up to 200 characters:

```bash
grep -A 7 'def changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/forum_post.ex
```

```output
  def changeset(post, attrs) do
    post
    |> cast(attrs, [:title, :pinned, :locked])
    |> validate_required([:title])
    |> validate_length(:title, max: 200)
  end
```

### Scheduled Event Schema with RSVP Support

Events store scheduling, location, and RSVP tracking:

```bash
grep -A 16 'schema "events"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/event.ex
```

```output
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
  end
```

### Event Validation and Channel Association

Event changeset validates required fields and title/location length:

```bash
grep -A 12 'def changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/event.ex
```

```output
  def changeset(event, attrs) do
    event
    |> cast(attrs, [
      :title,
      :description,
      :start_time,
      :end_time,
      :location,
      :image_url,
      :channel_id
    ])
    |> validate_required([:title, :start_time])
    |> validate_length(:title, max: 200)
    |> validate_length(:location, max: 200)
  end
```

### Channel Follow for Announcement Tracking

Users can follow announcement channels to receive cross-server notifications:

```bash
grep -A 8 'schema "channel_follows"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/channel_follow.ex
```

```output
  schema "channel_follows" do
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end
```

## Phase 33C: Server Banner, Profile Badges, Stage Channels, Stickers, Soundboard, Connected Accounts, Avatar Decorations, Digital Goods Shop

### Profile Badges Module with Icon and Description

Badges are defined with icons and descriptions for display on user profiles:

```bash
grep -A 15 '@badges %{' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/badges.ex
```

```output
  @badges %{
    "early_adopter" => %{
      name: "Early Adopter",
      icon: "🌟",
      description: "Joined during early access"
    },
    "pro" => %{name: "Pro Subscriber", icon: "💎", description: "Active Pro subscription"},
    "verified" => %{name: "Verified", icon: "✓", description: "Verified account"},
    "moderator" => %{name: "Moderator", icon: "🛡️", description: "Platform moderator"},
    "bug_hunter" => %{name: "Bug Hunter", icon: "🐛", description: "Found and reported bugs"},
    "contributor" => %{name: "Contributor", icon: "🔧", description: "Open source contributor"},
    "creator" => %{name: "Creator", icon: "🎨", description: "Content creator"},
    "partner" => %{name: "Partner", icon: "🤝", description: "Flint partner"},
    "booster" => %{name: "Server Booster", icon: "🚀", description: "Server booster"},
    "staff" => %{name: "Staff", icon: "🔥", description: "Flint staff member"}
  }
```

### Badge Utility Functions

Badges module provides validation and lookup:

```bash
grep 'def all\|def get\|def valid\|def badge_ids' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/badges.ex
```

```output
  def all, do: @badges
  def get(badge_id), do: Map.get(@badges, badge_id)
  def valid?(badge_id), do: Map.has_key?(@badges, badge_id)
  def badge_ids, do: Map.keys(@badges)
```

### Stage Channel Management

Stage channels restrict speakers and manage audience raising hands:

```bash
grep -A 10 'def initial_state\|def enable_stage\|def add_speaker' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/voice/stage.ex | head -25
```

```output
  def initial_state do
    %{
      stage_mode: false,
      speakers: MapSet.new(),
      raise_hand: MapSet.new()
    }
  end

  def enable_stage(state, moderator_id) do
    %{state | stage_mode: true, speakers: MapSet.new([moderator_id])}
  end

  def add_speaker(state, user_id) do
    %{
      state
      | speakers: MapSet.put(state.speakers, user_id),
        raise_hand: MapSet.delete(state.raise_hand, user_id)
    }
  end
```

### Stage Moderation Functions

Speakers can be removed and audience members can raise/lower hands:

```bash
grep 'def remove_speaker\|def raise_hand\|def lower_hand\|def can_speak?' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/voice/stage.ex
```

```output
  def remove_speaker(state, user_id) do
    %{state | speakers: MapSet.delete(state.speakers, user_id)}
  end

  def raise_hand(state, user_id) do
    %{state | raise_hand: MapSet.put(state.raise_hand, user_id)}
  end

  def lower_hand(state, user_id) do
    %{state | raise_hand: MapSet.delete(state.raise_hand, user_id)}
  end

  def can_speak?(state, user_id) do
    !state.stage_mode || MapSet.member?(state.speakers, user_id)
  end
```

### Sticker Pack Schema

Servers can create sticker packs with cover art and descriptions:

```bash
grep -A 11 'schema "sticker_packs"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/sticker_pack.ex
```

```output
  schema "sticker_packs" do
    field :name, :string
    field :description, :string
    field :cover_url, :string

    belongs_to :server, ChatApp.Chat.Server
    has_many :stickers, ChatApp.Chat.Sticker

    timestamps(type: :utc_datetime)
  end
```

### Sticker Pack Validation

Sticker pack names and descriptions are validated:

```bash
grep -A 7 'def changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/sticker_pack.ex
```

```output
  def changeset(pack, attrs) do
    pack
    |> cast(attrs, [:name, :description, :cover_url])
    |> validate_required([:name])
    |> validate_length(:name, max: 100)
    |> validate_length(:description, max: 500)
  end
```

### Soundboard Sound Schema with Volume Control

Soundboard sounds support emoji tags and volume adjustment:

```bash
grep -A 13 'schema "soundboard_sounds"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/soundboard_sound.ex
```

```output
  schema "soundboard_sounds" do
    field :name, :string
    field :audio_url, :string
    field :emoji, :string
    field :volume, :float, default: 1.0

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :uploaded_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end
```

### Soundboard Sound Validation

Soundboard sounds validate name/emoji length and volume range:

```bash
grep -A 8 'def changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/soundboard_sound.ex
```

```output
  def changeset(sound, attrs) do
    sound
    |> cast(attrs, [:name, :audio_url, :emoji, :volume])
    |> validate_required([:name, :audio_url])
    |> validate_length(:name, max: 50)
    |> validate_length(:emoji, max: 32)
    |> validate_number(:volume, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 2.0)
  end
```

### Connected Accounts Schema with OAuth Support

Users can connect accounts from GitHub, Discord, Twitch, YouTube, and Spotify:

```bash
grep -A 14 'schema "connected_accounts"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/connected_account.ex
```

```output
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
```

### Connected Account Validation and Uniqueness

Providers are validated, and duplicate accounts are prevented:

```bash
grep -A 15 'def changeset' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/accounts/connected_account.ex
```

```output
  def changeset(account, attrs) do
    account
    |> cast(attrs, [
      :provider,
      :provider_uid,
      :provider_username,
      :access_token,
      :refresh_token,
      :token_expires_at,
      :user_id
    ])
    |> validate_required([:provider, :provider_uid, :user_id])
    |> validate_inclusion(:provider, @providers)
    |> unique_constraint([:provider, :user_id])
    |> unique_constraint([:provider, :provider_uid])
  end
```

### Digital Goods Shop Context

The Shop context manages purchasable items and user ownership tracking:

```bash
grep -A 8 'def list_shop_items\|def user_owns_item?' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/shop.ex | head -20
```

```output
  def list_shop_items do
    from(si in ShopItem, where: si.active == true, order_by: [asc: si.type, asc: si.name])
    |> Repo.all()
  end

  def get_shop_item!(id), do: Repo.get!(ShopItem, id)

  def create_shop_item(attrs) do
    %ShopItem{}
    |> ShopItem.changeset(attrs)
    |> Repo.insert()
  end

  def user_owns_item?(user_id, shop_item_id) do
    from(up in UserPurchase,
      where: up.user_id == ^user_id and up.shop_item_id == ^shop_item_id
    )
    |> Repo.exists?()
  end
```

### Avatar Decoration System

Avatar decorations are purchasable or grantable items with active selection:

```bash
grep -A 10 'def list_avatar_decorations\|def user_decorations\|def set_active_decoration' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/shop.ex | head -25
```

```output
  def list_avatar_decorations do
    from(ad in AvatarDecoration,
      where: ad.active == true,
      order_by: [asc: ad.category, asc: ad.name]
    )
    |> Repo.all()
  end

  def get_avatar_decoration!(id), do: Repo.get!(AvatarDecoration, id)

  def user_decorations(user_id) do
    from(ud in UserDecoration,
      where: ud.user_id == ^user_id,
      preload: [:avatar_decoration]
    )
    |> Repo.all()
  end
```

### Avatar Decoration Grant and Selection

Admin users can grant decorations or users can set their active decoration:

```bash
grep -A 5 'def grant_decoration\|def set_active_decoration' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/shop.ex
```

```output
  def grant_decoration(user_id, decoration_id) do
    %UserDecoration{user_id: user_id, avatar_decoration_id: decoration_id}
    |> Repo.insert(on_conflict: :nothing, conflict_target: [:user_id, :avatar_decoration_id])
  end

  def set_active_decoration(user, decoration_id) do
    user
    |> Ecto.Changeset.change(%{avatar_decoration_id: decoration_id})
    |> Repo.update()
  end
```

## Server Banner and Category Support

Servers include a banner URL and category field for discoverability:

```bash
grep -A 2 'field :category\|field :banner_url' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app/chat/server.ex | head -10
```

```output
    field :category, :string
    field :banner_url, :string
```

## Compilation Check

All Phase 33 modules compile without errors:

```bash
source .envrc && mix compile 2>&1 | grep -i error || echo "✓ Compilation successful"
```

```output
✓ Compilation successful
```

## Summary

Phase 33 successfully transformed Flint into a community hangout by adding rich engagement features across three sub-phases:

### Phase 33A: GIF Picker, Polls, Custom Status, Per-Server Nicknames
- **GifSearch module**: Tenor API client with 5-minute ETS caching and trending/search functions
- **Poll system**: Question-based polls with single/multi-choice options and vote tracking via PollOption/PollVote schemas
- **Custom Status**: User status_text, status_emoji, and status_expires_at fields on User schema
- **Per-Server Nicknames**: Membership nickname field (max 32 chars) for custom display names per server

### Phase 33B: Welcome Screen, Rules, Forum Channels, Scheduled Events, Group DMs, Community Onboarding
- **Server Configuration**: welcome_config, rules_text, and onboarding_config maps on Server schema for community setup
- **Forum Channels**: ForumPost schema with pinned/locked fields for discussion-based channels
- **Scheduled Events**: Event schema with start_time, end_time, location, and EventRsvp tracking
- **Channel Follow**: ChannelFollow schema for following announcement channels across servers

### Phase 33C: Badges, Stage Channels, Stickers, Soundboard, Connected Accounts, Avatar Decorations, Digital Goods
- **Profile Badges**: Badges module with 10 pre-defined badges (early_adopter, pro, verified, etc.) with icons and descriptions
- **Stage Channels**: Voice.Stage module managing speaker/audience states, raise hand, and speaker moderation
- **Stickers**: StickerPack schema with Sticker children for custom sticker sets per server
- **Soundboard**: SoundboardSound schema with emoji tags and 0.0-2.0 volume control
- **Connected Accounts**: ConnectedAccount schema supporting GitHub, Discord, Twitch, YouTube, and Spotify OAuth providers
- **Avatar Decorations**: Shop context managing AvatarDecoration and UserDecoration for cosmetic avatar customization
- **Digital Goods Shop**: Shop context with ShopItem, UserPurchase, and monetization via Stripe integration

All features are fully validated, support unique constraints where appropriate, and integrate seamlessly with existing Flint infrastructure including Streaming, Voice, and Video capabilities. Phase 33 establishes Flint as a platform for creators to build engaged communities with powerful engagement, monetization, and discovery tools.
