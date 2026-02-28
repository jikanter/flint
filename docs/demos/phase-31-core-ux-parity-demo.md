# Phase 31: Core UX Parity

*2026-02-28T20:44:03Z by Showboat 0.6.1*
<!-- showboat-id: 38f816c4-0f50-4846-a217-963c0c4def86 -->

Phase 31 closes the UX gaps Discord users would immediately notice. It covers keyboard shortcuts & quick switcher (31A), channel categories & permission overrides (31B), message presentation improvements like spoilers and syntax highlighting (31C), and full-text search, accessibility & theme toggle (31D).

## 31A: Keyboard Shortcuts & Quick Switcher
Global keyboard shortcuts (Cmd+K, Esc, Up arrow, ?) and a quick switcher modal for instant navigation across servers, channels, and DMs.

```bash
echo '=== 31A: Keyboard & Navigation ===' && ls assets/js/keyboard-shortcuts.js assets/js/context-menu.js 2>&1 && echo '' && grep 'def handle_event.*quick_switcher' lib/chat_app_web/live/chat_live.ex | head -3
```

```output
=== 31A: Keyboard & Navigation ===
assets/js/context-menu.js
assets/js/keyboard-shortcuts.js

  def handle_event("toggle_quick_switcher", _, socket) do
  def handle_event("quick_switcher_search", %{"query" => query}, socket) do
  def handle_event("quick_switcher_navigate", %{"key" => "ArrowDown"}, socket) do
```

## 31B: Channel Categories & Permission Overrides
Collapsible channel categories, per-channel permission overrides (allow/deny bitfields), slow mode, and per-channel notification controls.

```bash
echo '=== 31B: Channel Organization ===' && head -15 lib/chat_app/chat/channel_category.ex && echo '' && head -15 lib/chat_app/chat/channel_override.ex
```

```output
=== 31B: Channel Organization ===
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
```

## 31C: Message Experience
Spoiler tags (||text||), syntax highlighting via highlight.js, message timestamp grouping, and thread unread tracking.

```bash
echo '=== 31C: Message Experience ===' && echo 'Spoiler tags:' && grep 'spoiler' lib/chat_app/chat/markdown.ex | head -3 && echo '' && echo 'Thread tracking:' && head -12 lib/chat_app/chat/thread_read.ex
```

```output
=== 31C: Message Experience ===
Spoiler tags:
    |> render_spoilers()
  # Apply spoiler syntax (||text||) outside of code blocks.
  defp render_spoilers(html) do

Thread tracking:
defmodule ChatApp.Chat.ThreadRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "thread_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :parent_message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end
```

## 31D: Search, Accessibility & Theme
Full-text search with PostgreSQL tsvector and GIN indexes, ARIA roles for screen readers, and dark/light theme toggle persisted per user.

```bash
echo '=== 31D: Search & Accessibility ===' && grep -E 'search_vector|to_tsquery' lib/chat_app/chat.ex | head -4 && echo '' && echo 'Theme field:' && grep 'theme' lib/chat_app/accounts/user.ex | head -3 && echo '' && echo 'Slow mode + notifications:' && grep -E 'slowmode|notification' lib/chat_app/chat/channel.ex | head -3
```

```output
=== 31D: Search & Accessibility ===
        tsquery = to_tsquery_string(parsed_query)
          where: fragment("search_vector @@ to_tsquery('english', ?)", ^tsquery),
  defp to_tsquery_string(query) do

Theme field:
    field :theme, :string, default: "dark"
    |> cast(attrs, [:username, :about_me, :avatar_url, :dm_policy, :theme])
    |> validate_inclusion(:theme, ~w(dark light))

Slow mode + notifications:
    field :slowmode_seconds, :integer, default: 0
  @slowmode_options [0, 5, 10, 30, 60, 120, 300, 600]
    |> cast(attrs, [:name, :type, :position, :bitrate, :nsfw, :slowmode_seconds, :category_id])
```

## Summary
Phase 31 achieves UX parity with Discord: global keyboard shortcuts with Cmd+K quick switcher, right-click context menus, collapsible channel categories, per-channel permission overrides with bitfield allow/deny, slow mode, per-channel notification controls, spoiler tags, syntax highlighting, full-text search via PostgreSQL tsvector, ARIA accessibility, thread unread tracking, and dark/light theme toggle.
