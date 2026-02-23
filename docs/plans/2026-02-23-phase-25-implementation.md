# Phase 25: Advanced Features Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement 7 deferred features: channel categories, per-channel notification settings, thread unread tracking, jump-to-reply, search date range, search highlighting, and presence count on server icons.

**Architecture:** Each feature is independent — schema changes first (Tasks 1-4), then context functions (Tasks 5-8), then LiveView integration (Tasks 9-14), then UI (Tasks 15-20). This ordering minimizes merge conflicts if features are parallelized.

**Tech Stack:** Phoenix 1.8, LiveView, Ecto, PostgreSQL, Tailwind CSS, daisyUI (Flint theme)

**Important:** Before any `mix` command, run `source .envrc` to load database env vars. The linter auto-formats files — always re-read a file before editing it.

---

### Task 1: Create ChannelCategory schema and migration

**Files:**
- Create: `lib/chat_app/chat/channel_category.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_channel_categories.exs`

**Step 1: Write the schema**

```elixir
# lib/chat_app/chat/channel_category.ex
defmodule ChatApp.Chat.ChannelCategory do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_categories" do
    field :name, :string
    field :position, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server
    has_many :channels, ChatApp.Chat.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(category, attrs) do
    category
    |> cast(attrs, [:name, :position])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 50)
  end
end
```

**Step 2: Generate and write the migration**

Run: `source .envrc && mix ecto.gen.migration create_channel_categories`

Edit the generated migration:

```elixir
def change do
  create table(:channel_categories) do
    add :name, :string, null: false
    add :position, :integer, default: 0, null: false
    add :server_id, references(:servers, on_delete: :delete_all), null: false

    timestamps(type: :utc_datetime)
  end

  create index(:channel_categories, [:server_id])
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`
Expected: Migration succeeds

**Step 4: Commit**

```bash
git add lib/chat_app/chat/channel_category.ex priv/repo/migrations/*_create_channel_categories.exs
git commit -m "feat: add ChannelCategory schema and migration"
```

---

### Task 2: Add category_id FK to channels

**Files:**
- Modify: `lib/chat_app/chat/channel.ex` (lines 5-22)
- Create: `priv/repo/migrations/TIMESTAMP_add_category_id_to_channels.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration add_category_id_to_channels`

Edit the generated migration:

```elixir
def change do
  alter table(:channels) do
    add :category_id, references(:channel_categories, on_delete: :nilify_all)
  end

  create index(:channels, [:category_id])
end
```

**Step 2: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 3: Update Channel schema**

Add to `lib/chat_app/chat/channel.ex` schema block (after line 10):
```elixir
belongs_to :category, ChatApp.Chat.ChannelCategory, foreign_key: :category_id
```

Update the changeset cast list (line 18) to include `:category_id`:
```elixir
|> cast(attrs, [:name, :type, :position, :category_id])
```

**Step 4: Commit**

```bash
git add lib/chat_app/chat/channel.ex priv/repo/migrations/*_add_category_id_to_channels.exs
git commit -m "feat: add category_id FK to channels table"
```

---

### Task 3: Create NotificationSetting schema and migration

**Files:**
- Create: `lib/chat_app/chat/notification_setting.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_notification_settings.exs`

**Step 1: Write the schema**

```elixir
# lib/chat_app/chat/notification_setting.ex
defmodule ChatApp.Chat.NotificationSetting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "notification_settings" do
    field :level, :string, default: "all"

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :channel, ChatApp.Chat.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(setting, attrs) do
    setting
    |> cast(attrs, [:level])
    |> validate_required([:level])
    |> validate_inclusion(:level, ~w(all mentions muted))
    |> unique_constraint([:user_id, :channel_id])
  end
end
```

**Step 2: Generate and write the migration**

Run: `source .envrc && mix ecto.gen.migration create_notification_settings`

```elixir
def change do
  create table(:notification_settings) do
    add :level, :string, null: false, default: "all"
    add :user_id, references(:users, on_delete: :delete_all), null: false
    add :channel_id, references(:channels, on_delete: :delete_all), null: false

    timestamps(type: :utc_datetime)
  end

  create unique_index(:notification_settings, [:user_id, :channel_id])
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Commit**

```bash
git add lib/chat_app/chat/notification_setting.ex priv/repo/migrations/*_create_notification_settings.exs
git commit -m "feat: add NotificationSetting schema and migration"
```

---

### Task 4: Create ThreadRead schema and migration

**Files:**
- Create: `lib/chat_app/chat/thread_read.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_thread_reads.exs`

**Step 1: Write the schema**

```elixir
# lib/chat_app/chat/thread_read.ex
defmodule ChatApp.Chat.ThreadRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "thread_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(thread_read, attrs) do
    thread_read
    |> cast(attrs, [:last_read_at])
    |> validate_required([:last_read_at])
    |> unique_constraint([:user_id, :message_id])
  end
end
```

**Step 2: Generate and write the migration**

Run: `source .envrc && mix ecto.gen.migration create_thread_reads`

```elixir
def change do
  create table(:thread_reads) do
    add :last_read_at, :utc_datetime, null: false
    add :user_id, references(:users, on_delete: :delete_all), null: false
    add :message_id, references(:messages, on_delete: :delete_all), null: false

    timestamps(type: :utc_datetime)
  end

  create unique_index(:thread_reads, [:user_id, :message_id])
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Commit**

```bash
git add lib/chat_app/chat/thread_read.ex priv/repo/migrations/*_create_thread_reads.exs
git commit -m "feat: add ThreadRead schema and migration"
```

---

### Task 5: Add ChannelCategory context functions

**Files:**
- Modify: `lib/chat_app/chat.ex` — add after the `## Channels` section (~line 233)
- Test: `test/chat_app/chat/channel_category_test.exs`

**Step 1: Write the failing test**

```elixir
# test/chat_app/chat/channel_category_test.exs
defmodule ChatApp.Chat.ChannelCategoryTest do
  use ChatApp.DataCase
  alias ChatApp.Chat
  import ChatApp.ChatFixtures

  describe "channel categories" do
    test "create_channel_category/2 creates a category" do
      {server, _user} = server_fixture()
      assert {:ok, category} = Chat.create_channel_category(%{name: "General"}, server)
      assert category.name == "General"
      assert category.server_id == server.id
      assert category.position == 0
    end

    test "list_channel_categories/1 returns categories ordered by position" do
      {server, _user} = server_fixture()
      {:ok, cat_b} = Chat.create_channel_category(%{name: "B", position: 1}, server)
      {:ok, cat_a} = Chat.create_channel_category(%{name: "A", position: 0}, server)
      categories = Chat.list_channel_categories(server.id)
      assert [^cat_a, ^cat_b] = Enum.map(categories, &%{&1 | updated_at: nil, inserted_at: nil}) |> then(fn _ -> categories end)
      assert hd(categories).id == cat_a.id
    end

    test "update_channel_category/2 updates name" do
      {server, _user} = server_fixture()
      {:ok, category} = Chat.create_channel_category(%{name: "Old"}, server)
      assert {:ok, updated} = Chat.update_channel_category(category, %{name: "New"})
      assert updated.name == "New"
    end

    test "delete_channel_category/1 deletes and nilifies channel category_ids" do
      {server, _user} = server_fixture()
      {:ok, category} = Chat.create_channel_category(%{name: "Dev"}, server)
      channel = channel_fixture(server, %{category_id: category.id})
      assert {:ok, _} = Chat.delete_channel_category(category)
      reloaded = Chat.get_channel!(channel.id)
      assert reloaded.category_id == nil
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/channel_category_test.exs --trace`
Expected: FAIL — functions not defined

**Step 3: Write implementation**

Add to `lib/chat_app/chat.ex` — add `alias ChatApp.Chat.ChannelCategory` to the aliases at top, then add these functions after `## Channels` section:

```elixir
## Channel Categories

def list_channel_categories(server_id) do
  from(cc in ChannelCategory,
    where: cc.server_id == ^server_id,
    order_by: [asc: cc.position, asc: cc.inserted_at]
  )
  |> Repo.all()
end

def create_channel_category(attrs, server) do
  %ChannelCategory{}
  |> ChannelCategory.changeset(attrs)
  |> Ecto.Changeset.put_change(:server_id, server.id)
  |> Repo.insert()
end

def update_channel_category(%ChannelCategory{} = category, attrs) do
  category
  |> ChannelCategory.changeset(attrs)
  |> Repo.update()
end

def delete_channel_category(%ChannelCategory{} = category) do
  Repo.delete(category)
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/chat/channel_category_test.exs --trace`
Expected: PASS (all 4 tests)

**Step 5: Run full test suite**

Run: `source .envrc && mix test`
Expected: All tests pass

**Step 6: Commit**

```bash
git add lib/chat_app/chat.ex test/chat_app/chat/channel_category_test.exs
git commit -m "feat: add channel category CRUD context functions"
```

---

### Task 6: Add NotificationSetting context functions

**Files:**
- Modify: `lib/chat_app/chat.ex`
- Test: `test/chat_app/chat/notification_setting_test.exs`

**Step 1: Write the failing test**

```elixir
# test/chat_app/chat/notification_setting_test.exs
defmodule ChatApp.Chat.NotificationSettingTest do
  use ChatApp.DataCase
  alias ChatApp.Chat
  import ChatApp.ChatFixtures
  import ChatApp.AccountsFixtures

  describe "notification settings" do
    test "get_notification_level/2 returns 'all' when no setting exists" do
      user = user_fixture()
      {server, _owner} = server_fixture()
      channel = channel_fixture(server)
      assert Chat.get_notification_level(user.id, channel.id) == "all"
    end

    test "set_notification_level/3 creates and updates setting" do
      user = user_fixture()
      {server, _owner} = server_fixture()
      channel = channel_fixture(server)

      assert {:ok, setting} = Chat.set_notification_level(user.id, channel.id, "muted")
      assert setting.level == "muted"

      assert {:ok, updated} = Chat.set_notification_level(user.id, channel.id, "mentions")
      assert updated.level == "mentions"
      assert updated.id == setting.id
    end

    test "notification_settings_for_server/2 returns map of channel_id => level" do
      user = user_fixture()
      {server, _owner} = server_fixture()
      ch1 = channel_fixture(server)
      ch2 = channel_fixture(server)
      Chat.set_notification_level(user.id, ch1.id, "muted")
      Chat.set_notification_level(user.id, ch2.id, "mentions")

      settings = Chat.notification_settings_for_server(user.id, server.id)
      assert settings[ch1.id] == "muted"
      assert settings[ch2.id] == "mentions"
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/notification_setting_test.exs --trace`

**Step 3: Write implementation**

Add `alias ChatApp.Chat.NotificationSetting` to aliases in `chat.ex`, then add:

```elixir
## Notification Settings

def get_notification_level(user_id, channel_id) do
  case Repo.get_by(NotificationSetting, user_id: user_id, channel_id: channel_id) do
    nil -> "all"
    setting -> setting.level
  end
end

def set_notification_level(user_id, channel_id, level) do
  case Repo.get_by(NotificationSetting, user_id: user_id, channel_id: channel_id) do
    nil ->
      %NotificationSetting{}
      |> NotificationSetting.changeset(%{level: level})
      |> Ecto.Changeset.put_change(:user_id, user_id)
      |> Ecto.Changeset.put_change(:channel_id, channel_id)
      |> Repo.insert()

    existing ->
      existing
      |> NotificationSetting.changeset(%{level: level})
      |> Repo.update()
  end
end

def notification_settings_for_server(user_id, server_id) do
  from(ns in NotificationSetting,
    join: c in Channel,
    on: c.id == ns.channel_id,
    where: c.server_id == ^server_id and ns.user_id == ^user_id,
    select: {ns.channel_id, ns.level}
  )
  |> Repo.all()
  |> Map.new()
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/chat/notification_setting_test.exs --trace`

**Step 5: Commit**

```bash
git add lib/chat_app/chat.ex test/chat_app/chat/notification_setting_test.exs
git commit -m "feat: add notification setting context functions"
```

---

### Task 7: Add ThreadRead context functions

**Files:**
- Modify: `lib/chat_app/chat.ex`
- Test: `test/chat_app/chat/thread_read_test.exs`

**Step 1: Write the failing test**

```elixir
# test/chat_app/chat/thread_read_test.exs
defmodule ChatApp.Chat.ThreadReadTest do
  use ChatApp.DataCase
  alias ChatApp.Chat
  import ChatApp.ChatFixtures
  import ChatApp.AccountsFixtures

  describe "thread reads" do
    test "mark_thread_read/2 creates read record" do
      user = user_fixture()
      {server, owner} = server_fixture()
      channel = channel_fixture(server)
      parent = message_fixture(channel, owner)

      assert {:ok, thread_read} = Chat.mark_thread_read(user.id, parent.id)
      assert thread_read.user_id == user.id
      assert thread_read.message_id == parent.id
      assert thread_read.last_read_at
    end

    test "mark_thread_read/2 updates existing record" do
      user = user_fixture()
      {server, owner} = server_fixture()
      channel = channel_fixture(server)
      parent = message_fixture(channel, owner)

      {:ok, first} = Chat.mark_thread_read(user.id, parent.id)
      Process.sleep(1000)
      {:ok, second} = Chat.mark_thread_read(user.id, parent.id)

      assert second.id == first.id
      assert DateTime.compare(second.last_read_at, first.last_read_at) in [:gt, :eq]
    end

    test "unread_thread_ids_for_channel/2 returns thread IDs with unread replies" do
      {server, owner} = server_fixture()
      channel = channel_fixture(server)
      parent = message_fixture(channel, owner)

      # Owner reads the thread
      Chat.mark_thread_read(owner.id, parent.id)

      # Someone replies after the read
      Process.sleep(1000)
      replier = user_fixture()
      Chat.create_membership(replier.id, server.id)
      message_fixture(channel, replier, %{"content" => "reply", "reply_to_id" => parent.id})

      unread_ids = Chat.unread_thread_ids_for_channel(owner.id, channel.id)
      assert parent.id in unread_ids
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/thread_read_test.exs --trace`

**Step 3: Write implementation**

Add `alias ChatApp.Chat.ThreadRead` to aliases in `chat.ex`, then add:

```elixir
## Thread Read Tracking

def mark_thread_read(user_id, message_id) do
  now = DateTime.utc_now(:second)

  case Repo.get_by(ThreadRead, user_id: user_id, message_id: message_id) do
    nil ->
      %ThreadRead{}
      |> ThreadRead.changeset(%{last_read_at: now})
      |> Ecto.Changeset.put_change(:user_id, user_id)
      |> Ecto.Changeset.put_change(:message_id, message_id)
      |> Repo.insert()

    existing ->
      existing
      |> ThreadRead.changeset(%{last_read_at: now})
      |> Repo.update()
  end
end

def unread_thread_ids_for_channel(user_id, channel_id) do
  from(tr in ThreadRead,
    join: m in Message,
    on: m.id == tr.message_id,
    where: tr.user_id == ^user_id and m.channel_id == ^channel_id,
    join: reply in Message,
    on: reply.reply_to_id == tr.message_id,
    where: reply.inserted_at > tr.last_read_at,
    select: tr.message_id,
    distinct: true
  )
  |> Repo.all()
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/chat/thread_read_test.exs --trace`

**Step 5: Commit**

```bash
git add lib/chat_app/chat.ex test/chat_app/chat/thread_read_test.exs
git commit -m "feat: add thread read tracking context functions"
```

---

### Task 8: Add search date range and list_messages_around context functions

**Files:**
- Modify: `lib/chat_app/chat.ex` — `search_messages/3` (lines 442-463) and new `list_messages_around/2`
- Test: `test/chat_app/chat/search_date_range_test.exs`

**Step 1: Write the failing test**

```elixir
# test/chat_app/chat/search_date_range_test.exs
defmodule ChatApp.Chat.SearchDateRangeTest do
  use ChatApp.DataCase
  alias ChatApp.Chat
  import ChatApp.ChatFixtures

  describe "search_messages date range" do
    test "filters by date_from" do
      {server, owner} = server_fixture()
      channel = channel_fixture(server)
      _old = message_fixture(channel, owner, %{"content" => "old searchable"})

      results =
        Chat.search_messages(server.id, "searchable",
          date_from: DateTime.utc_now() |> DateTime.add(1, :hour)
        )

      assert results == []
    end

    test "filters by date_to" do
      {server, owner} = server_fixture()
      channel = channel_fixture(server)
      _msg = message_fixture(channel, owner, %{"content" => "recent searchable"})

      results =
        Chat.search_messages(server.id, "searchable",
          date_to: ~U[2020-01-01 23:59:59Z]
        )

      assert results == []
    end
  end

  describe "list_messages_around/2" do
    test "returns messages around a target message" do
      {server, owner} = server_fixture()
      channel = channel_fixture(server)

      msgs = for i <- 1..10, do: message_fixture(channel, owner, %{"content" => "msg #{i}"})
      target = Enum.at(msgs, 4)

      around = Chat.list_messages_around(channel.id, target.id, limit: 3)
      assert length(around) > 0
      assert Enum.any?(around, &(&1.id == target.id))
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/search_date_range_test.exs --trace`

**Step 3: Update search_messages and add list_messages_around**

In `lib/chat_app/chat.ex`, update `search_messages/3` (around line 442):

```elixir
def search_messages(server_id, query, opts \\ []) do
  channel_id = Keyword.get(opts, :channel_id)
  user_id = Keyword.get(opts, :user_id)
  date_from = Keyword.get(opts, :date_from)
  date_to = Keyword.get(opts, :date_to)
  limit = Keyword.get(opts, :limit, 25)
  search_term = "%#{sanitize_like(query)}%"

  base =
    from(m in Message,
      join: c in Channel,
      on: c.id == m.channel_id,
      where: c.server_id == ^server_id,
      where: ilike(m.content, ^search_term),
      order_by: [desc: m.inserted_at],
      limit: ^limit,
      preload: [:user, :reactions, :channel, reply_to: :user]
    )

  base
  |> maybe_filter_channel(channel_id)
  |> maybe_filter_user(user_id)
  |> maybe_filter_date_from(date_from)
  |> maybe_filter_date_to(date_to)
  |> Repo.all()
end
```

Add after `maybe_filter_user/2`:

```elixir
defp maybe_filter_date_from(query, nil), do: query
defp maybe_filter_date_from(query, date_from), do: where(query, [m], m.inserted_at >= ^date_from)

defp maybe_filter_date_to(query, nil), do: query
defp maybe_filter_date_to(query, date_to), do: where(query, [m], m.inserted_at <= ^date_to)
```

Add `list_messages_around/3` near `list_messages/2`:

```elixir
def list_messages_around(channel_id, message_id, opts \\ []) do
  limit = Keyword.get(opts, :limit, 25)
  half = div(limit, 2)

  before_msgs =
    from(m in Message,
      where: m.channel_id == ^channel_id and m.id < ^message_id,
      order_by: [desc: m.id],
      limit: ^half,
      preload: ^@message_preloads
    )
    |> Repo.all()
    |> Enum.reverse()

  target =
    from(m in Message,
      where: m.id == ^message_id,
      preload: ^@message_preloads
    )
    |> Repo.one()

  after_msgs =
    from(m in Message,
      where: m.channel_id == ^channel_id and m.id > ^message_id,
      order_by: [asc: m.id],
      limit: ^half,
      preload: ^@message_preloads
    )
    |> Repo.all()

  case target do
    nil -> []
    msg -> before_msgs ++ [msg] ++ after_msgs
  end
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/chat/search_date_range_test.exs --trace`

**Step 5: Run full test suite**

Run: `source .envrc && mix test`

**Step 6: Commit**

```bash
git add lib/chat_app/chat.ex test/chat_app/chat/search_date_range_test.exs
git commit -m "feat: add date range search filters and list_messages_around"
```

---

### Task 9: Add search highlight helper

**Files:**
- Create: `lib/chat_app_web/helpers/search_helpers.ex`
- Test: `test/chat_app_web/helpers/search_helpers_test.exs`

**Step 1: Write the failing test**

```elixir
# test/chat_app_web/helpers/search_helpers_test.exs
defmodule ChatAppWeb.SearchHelpersTest do
  use ExUnit.Case, async: true
  alias ChatAppWeb.SearchHelpers

  describe "highlight_matches/2" do
    test "wraps matching text in mark tags" do
      result = SearchHelpers.highlight_matches("Hello world", "world")
      assert result == {:safe, "Hello <mark class=\"bg-flint-ember/20 text-flint-text rounded px-0.5\">world</mark>"}
    end

    test "is case insensitive" do
      result = SearchHelpers.highlight_matches("Hello World", "hello")
      {:safe, html} = result
      assert html =~ "<mark"
      assert html =~ "Hello"
    end

    test "escapes HTML in content" do
      result = SearchHelpers.highlight_matches("<script>alert('xss')</script> test", "test")
      {:safe, html} = result
      refute html =~ "<script>"
      assert html =~ "&lt;script&gt;"
      assert html =~ "<mark"
    end

    test "returns plain escaped text when no query" do
      result = SearchHelpers.highlight_matches("Hello", "")
      assert result == {:safe, "Hello"}
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app_web/helpers/search_helpers_test.exs --trace`

**Step 3: Write implementation**

```elixir
# lib/chat_app_web/helpers/search_helpers.ex
defmodule ChatAppWeb.SearchHelpers do
  @mark_class "bg-flint-ember/20 text-flint-text rounded px-0.5"

  def highlight_matches(text, query) when is_binary(text) and byte_size(query) > 0 do
    escaped = Phoenix.HTML.html_escape(text) |> Phoenix.HTML.safe_to_string()
    pattern = Regex.escape(query)

    highlighted =
      Regex.replace(~r/#{pattern}/i, escaped, fn match ->
        "<mark class=\"#{@mark_class}\">#{match}</mark>"
      end)

    {:safe, highlighted}
  end

  def highlight_matches(text, _query) when is_binary(text) do
    {:safe, Phoenix.HTML.html_escape(text) |> Phoenix.HTML.safe_to_string()}
  end

  def highlight_matches(nil, _query), do: {:safe, ""}
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app_web/helpers/search_helpers_test.exs --trace`

**Step 5: Commit**

```bash
git add lib/chat_app_web/helpers/search_helpers.ex test/chat_app_web/helpers/search_helpers_test.exs
git commit -m "feat: add search result highlighting helper"
```

---

### Task 10: Integrate channel categories into ChatLive

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` — mount (line 30), handle_params/load_server_and_channel (line 178), add new event handlers
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — channel sidebar (lines 80-198)

**Step 1: Add assigns to mount**

In `chat_live.ex` mount function (~line 30, after `assign(:channels, [])`), add:
```elixir
|> assign(:categories, [])
|> assign(:collapsed_categories, MapSet.new())
```

**Step 2: Load categories in load_server_and_channel**

In `load_server_and_channel/4` (~line 178, after `channels = Chat.list_channels(server.id)`), add:
```elixir
categories = Chat.list_channel_categories(server.id)
```

And in the assign chain for that function, add:
```elixir
|> assign(:categories, categories)
```

**Step 3: Add event handlers for category CRUD**

Add these handlers to `chat_live.ex`:

```elixir
def handle_event("create_category", %{"name" => name}, socket) do
  server = socket.assigns.server
  case Chat.create_channel_category(%{name: name}, server) do
    {:ok, _category} ->
      categories = Chat.list_channel_categories(server.id)
      {:noreply, assign(socket, :categories, categories)}
    {:error, _} ->
      {:noreply, socket}
  end
end

def handle_event("delete_category", %{"id" => id}, socket) do
  category = Repo.get!(ChannelCategory, String.to_integer(id))
  Chat.delete_channel_category(category)
  categories = Chat.list_channel_categories(socket.assigns.server.id)
  channels = Chat.list_channels(socket.assigns.server.id)
  {:noreply, socket |> assign(:categories, categories) |> assign(:channels, channels)}
end

def handle_event("toggle_category", %{"id" => id}, socket) do
  id = String.to_integer(id)
  collapsed = socket.assigns.collapsed_categories
  collapsed = if MapSet.member?(collapsed, id), do: MapSet.delete(collapsed, id), else: MapSet.put(collapsed, id)
  {:noreply, assign(socket, :collapsed_categories, collapsed)}
end

def handle_event("move_to_category", %{"channel_id" => ch_id, "category_id" => cat_id}, socket) do
  channel = Chat.get_channel!(ch_id)
  category_id = if cat_id == "", do: nil, else: String.to_integer(cat_id)
  Chat.update_channel(channel, %{category_id: category_id})
  channels = Chat.list_channels(socket.assigns.server.id)
  {:noreply, assign(socket, :channels, channels)}
end
```

**Step 4: Update channel sidebar template**

Replace the text channels section (lines 80-198 of `chat_live.html.heex`) with category-grouped rendering. The key structure:

- If categories exist: render each category as a collapsible group, then uncategorized channels
- If no categories: render flat list as before (backwards-compatible)
- Voice channels remain in their own section unchanged

Group channels by `category_id` using:
```elixir
<% grouped = Enum.group_by(Enum.filter(@channels, & &1.type == "text"), & &1.category_id) %>
```

For each category, render a header with chevron toggle, then its channels (hidden if collapsed). Uncategorized channels (`category_id == nil`) render under "Uncategorized" header if categories exist, or with no header if no categories.

**Step 5: Run tests and verify**

Run: `source .envrc && mix test`

**Step 6: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: integrate channel categories into sidebar with collapsible groups"
```

---

### Task 11: Integrate notification settings into ChatLive

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` — load_server_and_channel, handle_info({:new_message})
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — channel sidebar context menu

**Step 1: Load notification settings in load_server_and_channel**

After loading members (~line 180), add:
```elixir
notification_settings = Chat.notification_settings_for_server(user.id, server.id)
```

Add to mount assigns:
```elixir
|> assign(:notification_settings, %{})
```

Add to load_server_and_channel assigns:
```elixir
|> assign(:notification_settings, notification_settings)
```

**Step 2: Add context menu to channel sidebar**

Add a right-click context menu in the template. When a channel is right-clicked, show a small popover with three radio-style options. Use `phx-click` on each option to call `set_notification_level`.

Add to the channel list item (inside the channel `<div>` around line 97):
```html
<div phx-click-away={"JS.hide(to: \"#ctx-menu-#{channel.id}\")"}>
  <!-- Existing channel link gets phx-contextmenu to show menu -->
  <!-- Context menu popover (hidden by default) -->
  <div id={"ctx-menu-#{channel.id}"} class="hidden absolute z-50 bg-flint-channel border border-flint-input rounded-lg shadow-xl p-1 min-w-[180px]" ...>
    <button phx-click="set_notification_level" phx-value-channel-id={channel.id} phx-value-level="all">All Messages</button>
    <button phx-click="set_notification_level" phx-value-channel-id={channel.id} phx-value-level="mentions">Mentions Only</button>
    <button phx-click="set_notification_level" phx-value-channel-id={channel.id} phx-value-level="muted">Muted</button>
  </div>
</div>
```

Show a bell-slash icon on muted channels, bell icon on mentions-only.

**Step 3: Add event handler**

```elixir
def handle_event("set_notification_level", %{"channel-id" => ch_id, "level" => level}, socket) do
  user = socket.assigns.current_scope.user
  Chat.set_notification_level(user.id, String.to_integer(ch_id), level)
  settings = Chat.notification_settings_for_server(user.id, socket.assigns.server.id)
  {:noreply, assign(socket, :notification_settings, settings)}
end
```

**Step 4: Gate unread counts and notifications by setting**

In `handle_info({:new_message, message}, socket)` (~line 1254), before incrementing unread counts and pushing browser_notify, check the notification level:

```elixir
notification_level = Map.get(socket.assigns.notification_settings, message.channel_id, "all")
```

- If `"muted"`: skip unread increment, skip mention increment, skip browser_notify
- If `"mentions"`: skip unread increment, only count mentions, only notify on mentions
- If `"all"`: current behavior

**Step 5: Run tests**

Run: `source .envrc && mix test`

**Step 6: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add per-channel notification settings with context menu"
```

---

### Task 12: Integrate thread unread tracking into ChatLive

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` — load_server_and_channel, open_thread handler, handle_info({:new_message})
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — reply count badge (lines 885-896)

**Step 1: Add assigns**

In mount, add:
```elixir
|> assign(:unread_thread_ids, MapSet.new())
```

**Step 2: Load unread threads in load_server_and_channel**

After loading messages, add:
```elixir
unread_thread_ids = MapSet.new(Chat.unread_thread_ids_for_channel(user.id, channel.id))
```

Add to assigns:
```elixir
|> assign(:unread_thread_ids, unread_thread_ids)
```

**Step 3: Mark thread read when opening thread panel**

In the existing `handle_event("open_thread", ...)` handler, add after loading thread messages:
```elixir
Chat.mark_thread_read(socket.assigns.current_scope.user.id, parent.id)
unread_thread_ids = MapSet.delete(socket.assigns.unread_thread_ids, parent.id)
```

Add `|> assign(:unread_thread_ids, unread_thread_ids)` to the socket assigns.

**Step 4: Update reply count badge in template**

At lines 885-896, add a blue dot indicator when the thread has unreads:

```heex
<% reply_count = Map.get(@reply_counts, message.id, 0) %>
<button
  :if={reply_count > 0}
  phx-click="open_thread"
  phx-value-id={message.id}
  class="flex items-center gap-1 text-xs text-flint-ember hover:underline mt-1"
>
  <.icon name="hero-chat-bubble-left" class="size-3.5" />
  <span>
    {reply_count} {if reply_count == 1, do: "reply", else: "replies"}
  </span>
  <span
    :if={MapSet.member?(@unread_thread_ids, message.id)}
    class="w-2 h-2 rounded-full bg-blue-500"
  />
</button>
```

**Step 5: Update unread_thread_ids on new reply**

In `handle_info({:new_message, message}, socket)`, after updating reply_counts, add:
```elixir
unread_thread_ids =
  if message.reply_to_id && message.user_id != socket.assigns.current_scope.user.id do
    # Only mark as unread if user has previously interacted with this thread
    if MapSet.member?(socket.assigns.unread_thread_ids, message.reply_to_id) ||
       Repo.get_by(ThreadRead, user_id: socket.assigns.current_scope.user.id, message_id: message.reply_to_id) do
      MapSet.put(socket.assigns.unread_thread_ids, message.reply_to_id)
    else
      socket.assigns.unread_thread_ids
    end
  else
    socket.assigns.unread_thread_ids
  end
```

Add `|> assign(:unread_thread_ids, unread_thread_ids)` to the final assigns.

**Step 6: Run tests and commit**

Run: `source .envrc && mix test`

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add thread unread tracking with blue dot indicator"
```

---

### Task 13: Implement jump-to-reply navigation

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` — add handle_event("jump_to_message")
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — reply context block (lines 711-722)
- Modify: `assets/css/app.css` — highlight animation

**Step 1: Add highlight animation to app.css**

Add to `assets/css/app.css`:
```css
@keyframes highlight-fade {
  0% { background-color: rgba(232, 97, 60, 0.25); }
  100% { background-color: transparent; }
}

.message-highlight {
  animation: highlight-fade 1.5s ease-out;
}
```

**Step 2: Make reply context clickable**

Update lines 711-722 of `chat_live.html.heex` — wrap the reply context in a clickable div:

```heex
<%= if message.reply_to && message.reply_to.user do %>
  <div
    class="flex items-center gap-1.5 text-xs text-flint-muted mb-0.5 cursor-pointer hover:text-flint-text"
    phx-click="jump_to_message"
    phx-value-id={message.reply_to_id}
  >
    <.icon name="hero-arrow-uturn-left" class="size-3" />
    <span class="font-medium text-flint-text">
      {message.reply_to.user.username || message.reply_to.user.email}
    </span>
    <span class="truncate max-w-xs opacity-70">
      {message.reply_to.content || "attachment"}
    </span>
  </div>
<% end %>
```

**Step 3: Add event handler**

```elixir
def handle_event("jump_to_message", %{"id" => id}, socket) do
  message_id = String.to_integer(id)

  # Check if message is in current stream by checking if it exists in our loaded messages
  case Chat.get_message(message_id) do
    nil ->
      {:noreply, put_flash(socket, :error, "Original message was deleted")}

    message ->
      if message.channel_id == socket.assigns.channel.id do
        # Push client event to scroll to and highlight the message
        {:noreply, push_event(socket, "scroll_to_message", %{id: "messages-#{message_id}"})}
      else
        # Message is in a different channel — navigate there
        {:noreply,
         push_navigate(socket,
           to: ~p"/chat/servers/#{socket.assigns.server.id}/channels/#{message.channel_id}"
         )}
      end
  end
end
```

Note: You'll need to add `get_message/1` (non-bang) to `chat.ex` if it doesn't exist:
```elixir
def get_message(id), do: Repo.get(Message, id)
```

**Step 4: Add client-side scroll handler**

In the ScrollBottom hook (colocated in `chat_live.html.heex`), or as a new hook, handle the `scroll_to_message` event:

```javascript
this.handleEvent("scroll_to_message", ({id}) => {
  const el = document.getElementById(id);
  if (el) {
    el.scrollIntoView({ behavior: "smooth", block: "center" });
    el.classList.add("message-highlight");
    setTimeout(() => el.classList.remove("message-highlight"), 1500);
  }
});
```

**Step 5: Run tests and commit**

Run: `source .envrc && mix test`

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex assets/css/app.css
git commit -m "feat: add jump-to-reply navigation with highlight animation"
```

---

### Task 14: Integrate search date range filter and highlighting into UI

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — search modal (lines 1765-1859)
- Modify: `lib/chat_app_web/live/chat_live.ex` — search event handler

**Step 1: Add date inputs to search modal**

In the search modal, after the channel/user filter `<select>` elements (after line 1822), add:

```heex
<div class="flex gap-2 mt-2">
  <div class="flex items-center gap-1">
    <label class="text-xs text-flint-muted">From:</label>
    <input
      type="date"
      name="date_from"
      value={@search_date_from}
      class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5"
    />
  </div>
  <div class="flex items-center gap-1">
    <label class="text-xs text-flint-muted">To:</label>
    <input
      type="date"
      name="date_to"
      value={@search_date_to}
      class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5"
    />
  </div>
</div>
```

**Step 2: Add assigns to mount**

```elixir
|> assign(:search_date_from, nil)
|> assign(:search_date_to, nil)
```

**Step 3: Update search event handler**

In the existing `handle_event("search_messages", params, socket)`, extract date params:

```elixir
date_from = case params["date_from"] do
  "" -> nil
  nil -> nil
  d -> DateTime.new!(Date.from_iso8601!(d), ~T[00:00:00], "Etc/UTC")
end

date_to = case params["date_to"] do
  "" -> nil
  nil -> nil
  d -> DateTime.new!(Date.from_iso8601!(d), ~T[23:59:59], "Etc/UTC")
end
```

Pass to search:
```elixir
results = Chat.search_messages(server.id, query,
  channel_id: channel_id,
  user_id: user_id,
  date_from: date_from,
  date_to: date_to
)
```

Assign:
```elixir
|> assign(:search_date_from, params["date_from"])
|> assign(:search_date_to, params["date_to"])
```

**Step 4: Apply highlighting in search results**

Import the helper in `chat_live.ex`:
```elixir
import ChatAppWeb.SearchHelpers, only: [highlight_matches: 2]
```

Or add it to the assigns for template use. In the template, replace line 1850:

```heex
<%!-- Old: --%>
<%!-- <p class="text-sm text-flint-text break-words">{result.content}</p> --%>

<%!-- New: --%>
<p class="text-sm text-flint-text break-words">
  {ChatAppWeb.SearchHelpers.highlight_matches(result.content, @search_query)}
</p>
```

**Step 5: Run tests and commit**

Run: `source .envrc && mix test`

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add search date range filter and result highlighting"
```

---

### Task 15: Implement presence count on server icons

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` — mount, handle_params, presence handlers
- Modify: `lib/chat_app_web/live/chat_live.html.heex` — server icon sidebar (lines 36-48)

**Step 1: Add assign to mount**

```elixir
|> assign(:server_online_counts, %{})
```

**Step 2: Subscribe to all server presence topics on mount**

In the `if connected?(socket)` block (~line 94), after tracking global presence, add:

```elixir
# Subscribe to all server presence topics for online counts
for server <- servers do
  Phoenix.PubSub.subscribe(ChatApp.PubSub, "presence:server:#{server.id}")
end

server_online_counts =
  for server <- servers, into: %{} do
    count = ChatAppWeb.Presence.list("presence:server:#{server.id}") |> map_size()
    {server.id, count}
  end
```

Assign `server_online_counts` on the socket.

**Step 3: Handle presence diffs for counts**

Add/update the presence diff handler to update counts:

```elixir
def handle_info(%{event: "presence_diff", topic: "presence:server:" <> server_id_str}, socket) do
  server_id = String.to_integer(server_id_str)
  count = Presence.list("presence:server:#{server_id}") |> map_size()

  server_online_counts = Map.put(socket.assigns.server_online_counts, server_id, count)

  # Also update the current server's online IDs if this is the active server
  socket =
    if socket.assigns.server && socket.assigns.server.id == server_id do
      topic = "presence:server:#{server_id}"
      socket
      |> assign(:online_user_ids, presence_user_ids(topic))
      |> assign(:user_statuses, presence_statuses(topic))
    else
      socket
    end

  {:noreply, assign(socket, :server_online_counts, server_online_counts)}
end
```

**Step 4: Add badge to server icons in template**

Update the server icon loop (lines 36-48):

```heex
<%= for server <- @servers do %>
  <div class="relative">
    <.link
      navigate={~p"/chat/servers/#{server.id}"}
      class={"flex items-center justify-center w-12 h-12 rounded-full text-white font-bold text-lg transition-all duration-200 " <>
      if(@server && @server.id == server.id,
        do: "bg-flint-ember rounded-2xl",
        else: "bg-flint-input hover:bg-flint-ember hover:rounded-2xl"
      )}
      title={server.name}
    >
      {server_initial(server.name)}
    </.link>
    <span
      :if={Map.get(@server_online_counts, server.id, 0) > 1}
      class="absolute -bottom-1 -right-1 min-w-[16px] h-4 flex items-center justify-center rounded-full bg-flint-green text-white text-[10px] font-bold px-0.5 ring-2 ring-flint-server"
    >
      {Map.get(@server_online_counts, server.id, 0)}
    </span>
  </div>
<% end %>
```

**Step 5: Run tests and commit**

Run: `source .envrc && mix test`

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add presence count badges on server icons"
```

---

### Task 16: Update ROADMAP and final test pass

**Files:**
- Modify: `docs/ROADMAP.md`

**Step 1: Run full test suite**

Run: `source .envrc && mix test`
Expected: All tests pass

**Step 2: Update ROADMAP**

Mark Phase 25 items as done (except Group DMs). Update Phase 25 header to `[DONE]`. Move Group DMs to a future phase or backlog. Update `Last updated` date.

**Step 3: Commit**

```bash
git add docs/ROADMAP.md
git commit -m "docs: mark Phase 25 as done in ROADMAP"
```

---

## Execution Order Summary

| Task | Description | Dependencies |
|------|-------------|-------------|
| 1 | ChannelCategory schema + migration | None |
| 2 | Add category_id FK to channels | Task 1 |
| 3 | NotificationSetting schema + migration | None |
| 4 | ThreadRead schema + migration | None |
| 5 | ChannelCategory context functions + tests | Tasks 1-2 |
| 6 | NotificationSetting context functions + tests | Task 3 |
| 7 | ThreadRead context functions + tests | Task 4 |
| 8 | Search date range + list_messages_around + tests | None |
| 9 | Search highlight helper + tests | None |
| 10 | Channel categories LiveView integration | Task 5 |
| 11 | Notification settings LiveView integration | Task 6 |
| 12 | Thread unread tracking LiveView integration | Task 7 |
| 13 | Jump-to-reply navigation | Task 8 |
| 14 | Search date range + highlighting UI | Tasks 8-9 |
| 15 | Presence count on server icons | None |
| 16 | ROADMAP update + final test pass | All |

**Parallelizable groups:**
- Tasks 1-4 (all schema/migration, independent)
- Tasks 5-9 (context functions, mostly independent after their schema tasks)
- Tasks 10-15 (LiveView integration, can be done in any order after their context tasks)
