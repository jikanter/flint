# Phase 25: Advanced Features & Remaining Deferrals — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement 7 features: channel categories (collapsible, reorderable), per-channel notification settings (all/mentions/muted), thread unread tracking, jump-to-reply navigation, search date range filter, search result highlighting, and presence count badges on server icons.

**Architecture:** 3 new database tables (channel_categories, channel_notification_settings, thread_reads), 1 schema modification (channels.category_id FK). All features are server-rendered via LiveView with minimal JS (one colocated hook for scroll-to-message). No new dependencies.

**Tech Stack:** Ecto migrations, Phoenix LiveView, Tailwind CSS, colocated JS hooks, PostgreSQL.

---

## Task 1: ChannelCategory Schema & Migration

**Files:**
- Create: `lib/chat_app/chat/channel_category.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_channel_categories.exs` (via mix task)
- Test: `test/chat_app/chat/channel_category_test.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration create_channel_categories`

**Step 2: Write the migration**

Edit the generated migration file:

```elixir
defmodule ChatApp.Repo.Migrations.CreateChannelCategories do
  use Ecto.Migration

  def change do
    create table(:channel_categories) do
      add :name, :string, null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :position, :integer, default: 0, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:channel_categories, [:server_id, :position])

    alter table(:channels) do
      add :category_id, references(:channel_categories, on_delete: :nilify_all)
    end

    create index(:channels, [:category_id])
  end
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Write the failing test**

Create `test/chat_app/chat/channel_category_test.exs`:

```elixir
defmodule ChatApp.Chat.ChannelCategoryTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat.ChannelCategory

  describe "changeset/2" do
    test "valid with name" do
      changeset = ChannelCategory.changeset(%ChannelCategory{}, %{name: "General"})
      assert changeset.valid?
    end

    test "requires name" do
      changeset = ChannelCategory.changeset(%ChannelCategory{}, %{})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates name length" do
      long_name = String.duplicate("a", 101)
      changeset = ChannelCategory.changeset(%ChannelCategory{}, %{name: long_name})
      refute changeset.valid?
    end
  end
end
```

**Step 5: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/channel_category_test.exs`
Expected: FAIL — module ChannelCategory not found.

**Step 6: Write the schema**

Create `lib/chat_app/chat/channel_category.ex`:

```elixir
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
    |> validate_length(:name, min: 1, max: 100)
  end
end
```

**Step 7: Update Channel schema**

In `lib/chat_app/chat/channel.ex`, add to the schema block (after `belongs_to :server`):

```elixir
belongs_to :category, ChatApp.Chat.ChannelCategory
```

Add `:category_id` to the cast list in `changeset/2`.

**Step 8: Run tests**

Run: `source .envrc && mix test test/chat_app/chat/channel_category_test.exs`
Expected: All pass.

**Step 9: Commit**

```bash
git add lib/chat_app/chat/channel_category.ex lib/chat_app/chat/channel.ex test/chat_app/chat/channel_category_test.exs priv/repo/migrations/*_create_channel_categories.exs
git commit -m "feat: add ChannelCategory schema and channels.category_id FK"
```

---

## Task 2: Category Context Functions

**Files:**
- Modify: `lib/chat_app/chat.ex` (add category CRUD functions)
- Test: `test/chat_app/chat/category_context_test.exs`

**Step 1: Write failing tests**

Create `test/chat_app/chat/category_context_test.exs`:

```elixir
defmodule ChatApp.Chat.CategoryContextTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat
  alias ChatApp.Chat.ChannelCategory

  import ChatApp.AccountsFixtures

  defp create_server(_) do
    user = user_fixture()
    scope = %ChatApp.Accounts.Scope{user: user}
    {:ok, server} = Chat.create_server(scope, %{name: "Test Server"})
    %{server: server, user: user, scope: scope}
  end

  describe "list_categories/1" do
    setup [:create_server]

    test "returns categories ordered by position", %{server: server} do
      categories = Chat.list_categories(server.id)
      assert length(categories) >= 2
      positions = Enum.map(categories, & &1.position)
      assert positions == Enum.sort(positions)
    end
  end

  describe "create_category/2" do
    setup [:create_server]

    test "creates a category for the server", %{server: server} do
      {:ok, category} = Chat.create_category(server.id, %{name: "Gaming"})
      assert category.name == "Gaming"
      assert category.server_id == server.id
    end

    test "auto-assigns position after existing categories", %{server: server} do
      {:ok, cat} = Chat.create_category(server.id, %{name: "New"})
      existing = Chat.list_categories(server.id)
      assert cat.position == length(existing) - 1
    end
  end

  describe "update_category/2" do
    setup [:create_server]

    test "renames a category", %{server: server} do
      [cat | _] = Chat.list_categories(server.id)
      {:ok, updated} = Chat.update_category(cat, %{name: "Renamed"})
      assert updated.name == "Renamed"
    end
  end

  describe "delete_category/1" do
    setup [:create_server]

    test "deletes category and nullifies channel category_ids", %{server: server} do
      [cat | _] = Chat.list_categories(server.id)
      {:ok, _} = Chat.delete_category(cat)
      refute Repo.get(ChannelCategory, cat.id)
    end
  end

  describe "move_category/2" do
    setup [:create_server]

    test "swaps positions of adjacent categories", %{server: server} do
      [cat1, cat2 | _] = Chat.list_categories(server.id)
      original_pos1 = cat1.position
      original_pos2 = cat2.position

      {:ok, _} = Chat.move_category(cat1, :down)

      updated1 = Repo.get(ChannelCategory, cat1.id)
      updated2 = Repo.get(ChannelCategory, cat2.id)
      assert updated1.position == original_pos2
      assert updated2.position == original_pos1
    end
  end

  describe "move_channel_to_category/2" do
    setup [:create_server]

    test "moves a channel to a different category", %{server: server} do
      categories = Chat.list_categories(server.id)
      channels = Chat.list_channels(server.id)
      channel = List.first(channels)
      target_cat = List.last(categories)

      {:ok, updated} = Chat.move_channel_to_category(channel, target_cat.id)
      assert updated.category_id == target_cat.id
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/category_context_test.exs`
Expected: FAIL — functions not defined.

**Step 3: Implement context functions**

Add to `lib/chat_app/chat.ex` (after the existing channel functions, around line 285):

```elixir
# --- Channel Categories ---

alias ChatApp.Chat.ChannelCategory

def list_categories(server_id) do
  from(c in ChannelCategory,
    where: c.server_id == ^server_id,
    order_by: [asc: c.position],
    preload: [channels: ^from(ch in Channel, order_by: [asc: ch.position, asc: ch.inserted_at])]
  )
  |> Repo.all()
end

def create_category(server_id, attrs) do
  max_pos =
    from(c in ChannelCategory, where: c.server_id == ^server_id, select: max(c.position))
    |> Repo.one() || -1

  %ChannelCategory{server_id: server_id, position: max_pos + 1}
  |> ChannelCategory.changeset(attrs)
  |> Repo.insert()
end

def update_category(%ChannelCategory{} = category, attrs) do
  category
  |> ChannelCategory.changeset(attrs)
  |> Repo.update()
end

def delete_category(%ChannelCategory{} = category) do
  Repo.delete(category)
end

def move_category(%ChannelCategory{} = category, direction) do
  offset = if direction == :up, do: -1, else: 1
  target_pos = category.position + offset

  sibling =
    from(c in ChannelCategory,
      where: c.server_id == ^category.server_id and c.position == ^target_pos
    )
    |> Repo.one()

  if sibling do
    Ecto.Multi.new()
    |> Ecto.Multi.update(:move, Ecto.Changeset.change(category, position: target_pos))
    |> Ecto.Multi.update(:swap, Ecto.Changeset.change(sibling, position: category.position))
    |> Repo.transaction()
  else
    {:ok, category}
  end
end

def move_channel_to_category(%Channel{} = channel, category_id) do
  channel
  |> Ecto.Changeset.change(category_id: category_id)
  |> Repo.update()
end
```

**Step 4: Update `create_server/2` to create default categories**

In `lib/chat_app/chat.ex`, inside the existing `create_server/2` Ecto.Multi (lines 35-83), add category creation steps. After the server insert and before the channel insert:

```elixir
|> Ecto.Multi.insert(:text_category, fn %{server: server} ->
  %ChannelCategory{name: "Text Channels", server_id: server.id, position: 0}
  |> ChannelCategory.changeset(%{})
end)
|> Ecto.Multi.insert(:voice_category, fn %{server: server} ->
  %ChannelCategory{name: "Voice Channels", server_id: server.id, position: 1}
  |> ChannelCategory.changeset(%{})
end)
```

Then update the `#general` channel insert to reference the text category:

```elixir
|> Ecto.Multi.insert(:general_channel, fn %{server: server, text_category: text_cat} ->
  %Channel{name: "general", server_id: server.id, type: "text", category_id: text_cat.id}
  |> Channel.changeset(%{})
end)
```

**Step 5: Run tests**

Run: `source .envrc && mix test test/chat_app/chat/category_context_test.exs`
Expected: All pass.

Run: `source .envrc && mix test`
Expected: Full suite passes.

**Step 6: Commit**

```bash
git add lib/chat_app/chat.ex test/chat_app/chat/category_context_test.exs
git commit -m "feat: add category context functions and default categories on server create"
```

---

## Task 3: Data Migration for Existing Channels

**Files:**
- Create: `priv/repo/migrations/TIMESTAMP_backfill_channel_categories.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration backfill_channel_categories`

**Step 2: Write the data migration**

```elixir
defmodule ChatApp.Repo.Migrations.BackfillChannelCategories do
  use Ecto.Migration

  import Ecto.Query

  def up do
    # For each server, create default categories and assign existing channels
    servers = repo().all(from(s in "servers", select: s.id))

    for server_id <- servers do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      {1, [text_cat_id]} =
        repo().insert_all(
          "channel_categories",
          [%{name: "Text Channels", server_id: server_id, position: 0, inserted_at: now, updated_at: now}],
          returning: [:id]
        )

      {1, [voice_cat_id]} =
        repo().insert_all(
          "channel_categories",
          [%{name: "Voice Channels", server_id: server_id, position: 1, inserted_at: now, updated_at: now}],
          returning: [:id]
        )

      # Assign text channels
      from(c in "channels",
        where: c.server_id == ^server_id and c.type == "text"
      )
      |> repo().update_all(set: [category_id: text_cat_id.id])

      # Assign voice channels
      from(c in "channels",
        where: c.server_id == ^server_id and c.type == "voice"
      )
      |> repo().update_all(set: [category_id: voice_cat_id.id])
    end
  end

  def down do
    repo().update_all("channels", set: [category_id: nil])
    repo().delete_all("channel_categories")
  end
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Commit**

```bash
git add priv/repo/migrations/*_backfill_channel_categories.exs
git commit -m "feat: backfill channel categories for existing servers"
```

---

## Task 4: Channel Categories UI

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (add category assigns, event handlers)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:81-271` (replace hardcoded text/voice sections with category-driven rendering)

**Step 1: Update ChatLive to load categories**

In `chat_live.ex`, where channels are loaded for a server (the `load_server_data` or equivalent section where `list_channels` is called), replace with:

```elixir
categories = Chat.list_categories(server.id)
```

Add to socket assigns:
```elixir
|> assign(:categories, categories)
```

**Step 2: Add category event handlers**

In `chat_live.ex`, add:

```elixir
def handle_event("create_category", %{"name" => name}, socket) do
  server = socket.assigns.server

  case Chat.create_category(server.id, %{name: name}) do
    {:ok, _category} ->
      categories = Chat.list_categories(server.id)
      {:noreply, assign(socket, :categories, categories)}

    {:error, _changeset} ->
      {:noreply, put_flash(socket, :error, "Failed to create category")}
  end
end

def handle_event("rename_category", %{"id" => id, "name" => name}, socket) do
  category = Repo.get!(ChatApp.Chat.ChannelCategory, id)
  {:ok, _} = Chat.update_category(category, %{name: name})
  categories = Chat.list_categories(socket.assigns.server.id)
  {:noreply, assign(socket, :categories, categories)}
end

def handle_event("delete_category", %{"id" => id}, socket) do
  category = Repo.get!(ChatApp.Chat.ChannelCategory, id)
  {:ok, _} = Chat.delete_category(category)
  categories = Chat.list_categories(socket.assigns.server.id)
  {:noreply, assign(socket, :categories, categories)}
end

def handle_event("move_category", %{"id" => id, "direction" => dir}, socket) do
  category = Repo.get!(ChatApp.Chat.ChannelCategory, id)
  direction = if dir == "up", do: :up, else: :down
  {:ok, _} = Chat.move_category(category, direction)
  categories = Chat.list_categories(socket.assigns.server.id)
  {:noreply, assign(socket, :categories, categories)}
end

def handle_event("move_channel_to_category", %{"channel-id" => ch_id, "category-id" => cat_id}, socket) do
  channel = Chat.get_channel!(ch_id)
  {:ok, _} = Chat.move_channel_to_category(channel, String.to_integer(cat_id))
  categories = Chat.list_categories(socket.assigns.server.id)
  {:noreply, assign(socket, :categories, categories)}
end
```

**Step 3: Rewrite channel sidebar template**

Replace lines 81-271 in `chat_live.html.heex` with category-driven rendering. The key structure:

```heex
<div class="flex-1 overflow-y-auto px-2 py-2" id="channel-sidebar">
  <div :for={category <- @categories} id={"category-#{category.id}"} class="mb-3">
    <%!-- Category header --%>
    <div class="flex items-center justify-between group px-1 mb-1 cursor-pointer"
         phx-click={JS.toggle(to: "#cat-channels-#{category.id}") |> JS.toggle(to: "#cat-chevron-open-#{category.id}") |> JS.toggle(to: "#cat-chevron-closed-#{category.id}")}>
      <div class="flex items-center gap-1">
        <.icon name="hero-chevron-down" id={"cat-chevron-open-#{category.id}"} class="w-3 h-3 text-flint-muted" />
        <.icon name="hero-chevron-right" id={"cat-chevron-closed-#{category.id}"} class="w-3 h-3 text-flint-muted hidden" />
        <span class="text-xs font-semibold uppercase tracking-wide text-flint-muted">
          {category.name}
        </span>
      </div>
      <%!-- Admin controls --%>
      <div :if={@can_manage_channels} class="hidden group-hover:flex items-center gap-1">
        <button phx-click="move_category" phx-value-id={category.id} phx-value-direction="up"
                class="text-flint-muted hover:text-flint-text-primary" title="Move up">
          <.icon name="hero-chevron-up" class="w-3 h-3" />
        </button>
        <button phx-click="move_category" phx-value-id={category.id} phx-value-direction="down"
                class="text-flint-muted hover:text-flint-text-primary" title="Move down">
          <.icon name="hero-chevron-down" class="w-3 h-3" />
        </button>
        <button phx-click="delete_category" phx-value-id={category.id}
                data-confirm="Delete this category? Channels will be moved to uncategorized."
                class="text-flint-muted hover:text-red-400" title="Delete category">
          <.icon name="hero-x-mark" class="w-3 h-3" />
        </button>
      </div>
    </div>

    <%!-- Channel list within category --%>
    <div id={"cat-channels-#{category.id}"} class="space-y-0.5">
      <div :for={channel <- category.channels} id={"channel-#{channel.id}"}
           class={[
             "flex items-center gap-2 px-2 py-1 rounded-md cursor-pointer group text-sm",
             if(@channel && @channel.id == channel.id,
               do: "bg-flint-channel text-flint-text-primary",
               else: "text-flint-text-secondary hover:bg-flint-channel/50 hover:text-flint-text-primary")
           ]}>
        <%!-- Channel icon, name, unread badges, admin controls — reuse existing pattern --%>
        <.icon name={if(channel.type == "voice", do: "hero-speaker-wave", else: "hero-hashtag")} class="w-4 h-4 shrink-0" />
        <span class={[
          "flex-1 truncate",
          Map.get(@unread_counts, channel.id, 0) > 0 && "font-semibold text-flint-text-primary"
        ]}>
          <.link patch={~p"/chat/servers/#{@server.id}/channels/#{channel.id}"} class="block">
            {channel.name}
          </.link>
        </span>

        <%!-- Mention badge --%>
        <span :if={Map.get(@mention_counts, channel.id, 0) > 0}
              class="bg-red-500 text-white text-xs font-bold rounded-full px-1.5 min-w-[1.25rem] text-center">
          {Map.get(@mention_counts, channel.id)}
        </span>

        <%!-- Unread dot --%>
        <span :if={Map.get(@unread_counts, channel.id, 0) > 0 && Map.get(@mention_counts, channel.id, 0) == 0}
              class="w-2 h-2 bg-white rounded-full shrink-0" />

        <%!-- Move to category dropdown (admin only, on hover) --%>
        <select :if={@can_manage_channels}
                class="hidden group-hover:block w-16 text-xs bg-flint-server text-flint-text-secondary border-none rounded p-0"
                phx-change="move_channel_to_category"
                phx-value-channel-id={channel.id}>
          <option value="">Move...</option>
          <option :for={cat <- @categories} value={cat.id}>{cat.name}</option>
        </select>
      </div>
    </div>
  </div>

  <%!-- Create category button (admin only) --%>
  <button :if={@can_manage_channels}
          phx-click={JS.toggle(to: "#new-category-form")}
          class="w-full text-xs text-flint-muted hover:text-flint-text-primary py-1">
    + Add Category
  </button>
  <form id="new-category-form" class="hidden px-2 py-1" phx-submit="create_category">
    <input type="text" name="name" placeholder="Category name" required
           class="w-full bg-flint-server text-sm text-flint-text-primary border border-flint-channel rounded px-2 py-1" />
  </form>
</div>
```

**Step 4: Add `:can_manage_channels` assign**

In mount or server load:
```elixir
|> assign(:can_manage_channels, has_permission?(socket, :manage_channels))
```

**Step 5: Manually test**

1. Create a server → verify default "Text Channels" and "Voice Channels" categories appear
2. Create a new category → appears in sidebar
3. Reorder categories with arrows
4. Move a channel between categories
5. Collapse/expand categories
6. Delete a category → channels become uncategorized

**Step 6: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add channel categories UI with collapsible sections and reordering"
```

---

## Task 5: ChannelNotificationSetting Schema & Migration

**Files:**
- Create: `lib/chat_app/chat/channel_notification_setting.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_channel_notification_settings.exs`
- Test: `test/chat_app/chat/notification_setting_test.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration create_channel_notification_settings`

**Step 2: Write migration**

```elixir
defmodule ChatApp.Repo.Migrations.CreateChannelNotificationSettings do
  use Ecto.Migration

  def change do
    create table(:channel_notification_settings) do
      add :level, :string, null: false, default: "all"
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :channel_id, references(:channels, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:channel_notification_settings, [:user_id, :channel_id])
  end
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Write failing test**

Create `test/chat_app/chat/notification_setting_test.exs`:

```elixir
defmodule ChatApp.Chat.NotificationSettingTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat
  alias ChatApp.Chat.ChannelNotificationSetting

  import ChatApp.AccountsFixtures

  defp create_server_and_channel(_) do
    user = user_fixture()
    scope = %ChatApp.Accounts.Scope{user: user}
    {:ok, server} = Chat.create_server(scope, %{name: "Test"})
    channels = Chat.list_channels(server.id)
    channel = List.first(channels)
    %{user: user, server: server, channel: channel}
  end

  describe "get_notification_setting/2" do
    setup [:create_server_and_channel]

    test "returns 'all' by default", %{user: user, channel: channel} do
      assert Chat.get_notification_setting(user.id, channel.id) == "all"
    end
  end

  describe "set_notification_setting/3" do
    setup [:create_server_and_channel]

    test "creates a setting", %{user: user, channel: channel} do
      {:ok, setting} = Chat.set_notification_setting(user.id, channel.id, "muted")
      assert setting.level == "muted"
    end

    test "updates existing setting", %{user: user, channel: channel} do
      {:ok, _} = Chat.set_notification_setting(user.id, channel.id, "muted")
      {:ok, updated} = Chat.set_notification_setting(user.id, channel.id, "mentions")
      assert updated.level == "mentions"
    end

    test "rejects invalid level", %{user: user, channel: channel} do
      {:error, changeset} = Chat.set_notification_setting(user.id, channel.id, "invalid")
      assert %{level: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "notification_settings_for_server/2" do
    setup [:create_server_and_channel]

    test "returns map of channel_id to level", %{user: user, server: server, channel: channel} do
      {:ok, _} = Chat.set_notification_setting(user.id, channel.id, "muted")
      settings = Chat.notification_settings_for_server(user.id, server.id)
      assert Map.get(settings, channel.id) == "muted"
    end
  end
end
```

**Step 5: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/notification_setting_test.exs`

**Step 6: Write the schema**

Create `lib/chat_app/chat/channel_notification_setting.ex`:

```elixir
defmodule ChatApp.Chat.ChannelNotificationSetting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_notification_settings" do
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
  end
end
```

**Step 7: Add context functions to chat.ex**

Add to `lib/chat_app/chat.ex`:

```elixir
# --- Notification Settings ---

alias ChatApp.Chat.ChannelNotificationSetting

def get_notification_setting(user_id, channel_id) do
  case Repo.get_by(ChannelNotificationSetting, user_id: user_id, channel_id: channel_id) do
    nil -> "all"
    setting -> setting.level
  end
end

def set_notification_setting(user_id, channel_id, level) do
  case Repo.get_by(ChannelNotificationSetting, user_id: user_id, channel_id: channel_id) do
    nil ->
      %ChannelNotificationSetting{user_id: user_id, channel_id: channel_id}
      |> ChannelNotificationSetting.changeset(%{level: level})
      |> Repo.insert()

    existing ->
      existing
      |> ChannelNotificationSetting.changeset(%{level: level})
      |> Repo.update()
  end
end

def notification_settings_for_server(user_id, server_id) do
  from(ns in ChannelNotificationSetting,
    join: c in Channel, on: c.id == ns.channel_id,
    where: ns.user_id == ^user_id and c.server_id == ^server_id,
    select: {ns.channel_id, ns.level}
  )
  |> Repo.all()
  |> Map.new()
end
```

**Step 8: Run tests**

Run: `source .envrc && mix test test/chat_app/chat/notification_setting_test.exs`
Expected: All pass.

**Step 9: Commit**

```bash
git add lib/chat_app/chat/channel_notification_setting.ex lib/chat_app/chat.ex test/chat_app/chat/notification_setting_test.exs priv/repo/migrations/*_create_channel_notification_settings.exs
git commit -m "feat: add per-channel notification settings (all/mentions/muted)"
```

---

## Task 6: Wire Notification Settings into Unread Counts & UI

**Files:**
- Modify: `lib/chat_app/chat.ex:458-489` (update unread_counts and mention_counts queries)
- Modify: `lib/chat_app_web/live/chat_live.ex` (load notification settings, add event handler, respect settings in PubSub handler)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (add bell icon per channel, muted styling)

**Step 1: Update `unread_counts_for_server/2`**

Modify the function at line 458 to accept and respect notification settings:

```elixir
def unread_counts_for_server(user_id, server_id, notification_settings \\ %{}) do
  muted_ids = for {ch_id, "muted"} <- notification_settings, do: ch_id
  mentions_only_ids = for {ch_id, "mentions"} <- notification_settings, do: ch_id

  from(m in Message,
    join: c in Channel, on: c.id == m.channel_id,
    left_join: cr in ChannelRead,
      on: cr.channel_id == c.id and cr.user_id == ^user_id,
    where: c.server_id == ^server_id and c.type == "text",
    where: is_nil(cr.last_read_at) or m.inserted_at > cr.last_read_at,
    where: c.id not in ^muted_ids,
    where: c.id not in ^mentions_only_ids,
    group_by: c.id,
    select: {c.id, count(m.id)}
  )
  |> Repo.all()
  |> Map.new()
end
```

**Step 2: Load notification settings in ChatLive**

In `chat_live.ex`, when loading server data, add:

```elixir
notification_settings = Chat.notification_settings_for_server(user.id, server.id)
```

Pass to unread_counts:
```elixir
unread_counts = Chat.unread_counts_for_server(user.id, server.id, notification_settings)
```

Add to socket assigns:
```elixir
|> assign(:notification_settings, notification_settings)
```

**Step 3: Add notification setting event handler**

```elixir
def handle_event("set_notification", %{"channel-id" => ch_id, "level" => level}, socket) do
  user = socket.assigns.current_scope.user
  channel_id = String.to_integer(ch_id)
  {:ok, _} = Chat.set_notification_setting(user.id, channel_id, level)

  notification_settings = Chat.notification_settings_for_server(user.id, socket.assigns.server.id)
  unread_counts = Chat.unread_counts_for_server(user.id, socket.assigns.server.id, notification_settings)
  mention_counts = Chat.mention_counts_for_server(user.id, socket.assigns.server.id)

  {:noreply,
   socket
   |> assign(:notification_settings, notification_settings)
   |> assign(:unread_counts, unread_counts)
   |> assign(:mention_counts, mention_counts)}
end
```

**Step 4: Respect settings in PubSub message handler**

In the `handle_info({:new_message, ...})` handler (around line 1064), check notification settings before incrementing unread/sending browser notifications:

```elixir
ns_level = Map.get(socket.assigns.notification_settings, message.channel_id, "all")

# Skip unread increment for muted channels
should_count_unread = ns_level == "all"
should_count_mention = ns_level in ["all", "mentions"]
should_notify = ns_level != "muted"
```

**Step 5: Add bell icon and notification dropdown to channel sidebar**

In the channel item within categories (from Task 4), add a bell icon that opens a notification level picker:

```heex
<%!-- Notification bell (on hover) --%>
<div class="hidden group-hover:block relative">
  <button phx-click={JS.toggle(to: "#notif-menu-#{channel.id}")}
          class="text-flint-muted hover:text-flint-text-primary">
    <.icon name={
      case Map.get(@notification_settings, channel.id, "all") do
        "muted" -> "hero-bell-slash"
        _ -> "hero-bell"
      end
    } class="w-4 h-4" />
  </button>
  <div id={"notif-menu-#{channel.id}"} class="hidden absolute right-0 top-6 z-20 bg-flint-server border border-flint-channel rounded-lg shadow-lg py-1 w-36">
    <button phx-click="set_notification" phx-value-channel-id={channel.id} phx-value-level="all"
            class={["block w-full text-left px-3 py-1 text-sm hover:bg-flint-channel", Map.get(@notification_settings, channel.id, "all") == "all" && "text-flint-ember"]}>
      All Messages
    </button>
    <button phx-click="set_notification" phx-value-channel-id={channel.id} phx-value-level="mentions"
            class={["block w-full text-left px-3 py-1 text-sm hover:bg-flint-channel", Map.get(@notification_settings, channel.id, "all") == "mentions" && "text-flint-ember"]}>
      Mentions Only
    </button>
    <button phx-click="set_notification" phx-value-channel-id={channel.id} phx-value-level="muted"
            class={["block w-full text-left px-3 py-1 text-sm hover:bg-flint-channel", Map.get(@notification_settings, channel.id, "all") == "muted" && "text-flint-ember"]}>
      Muted
    </button>
  </div>
</div>
```

Add muted styling to the channel name:
```heex
<span class={[
  "flex-1 truncate",
  Map.get(@notification_settings, channel.id, "all") == "muted" && "opacity-40 italic"
]}>
```

**Step 6: Commit**

```bash
git add lib/chat_app/chat.ex lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: wire notification settings into unread counts and channel sidebar UI"
```

---

## Task 7: ThreadRead Schema, Migration & Context Functions

**Files:**
- Create: `lib/chat_app/chat/thread_read.ex`
- Create: `priv/repo/migrations/TIMESTAMP_create_thread_reads.exs`
- Modify: `lib/chat_app/chat.ex` (add thread read functions)
- Test: `test/chat_app/chat/thread_read_test.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration create_thread_reads`

**Step 2: Write migration**

```elixir
defmodule ChatApp.Repo.Migrations.CreateThreadReads do
  use Ecto.Migration

  def change do
    create table(:thread_reads) do
      add :last_read_at, :utc_datetime, null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :parent_message_id, references(:messages, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:thread_reads, [:user_id, :parent_message_id])
  end
end
```

**Step 3: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 4: Write schema**

Create `lib/chat_app/chat/thread_read.ex`:

```elixir
defmodule ChatApp.Chat.ThreadRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "thread_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :parent_message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(thread_read, attrs) do
    thread_read
    |> cast(attrs, [:last_read_at])
    |> validate_required([:last_read_at])
  end
end
```

**Step 5: Write failing test**

Create `test/chat_app/chat/thread_read_test.exs`:

```elixir
defmodule ChatApp.Chat.ThreadReadTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat

  import ChatApp.AccountsFixtures

  defp create_server_with_messages(_) do
    user = user_fixture()
    scope = %ChatApp.Accounts.Scope{user: user}
    {:ok, server} = Chat.create_server(scope, %{name: "Test"})
    channels = Chat.list_channels(server.id)
    channel = List.first(channels)

    {:ok, parent} = Chat.create_message(%{content: "parent", user_id: user.id, channel_id: channel.id})
    {:ok, reply} = Chat.create_message(%{content: "reply", user_id: user.id, channel_id: channel.id, reply_to_id: parent.id})

    %{user: user, channel: channel, parent: parent, reply: reply}
  end

  describe "mark_thread_read/2" do
    setup [:create_server_with_messages]

    test "creates a thread read record", %{user: user, parent: parent} do
      {:ok, tr} = Chat.mark_thread_read(user.id, parent.id)
      assert tr.user_id == user.id
      assert tr.parent_message_id == parent.id
    end

    test "updates existing record", %{user: user, parent: parent} do
      {:ok, _} = Chat.mark_thread_read(user.id, parent.id)
      {:ok, updated} = Chat.mark_thread_read(user.id, parent.id)
      assert updated.user_id == user.id
    end
  end

  describe "unread_thread_counts_for_channel/2" do
    setup [:create_server_with_messages]

    test "returns unread count for threads", %{user: user, channel: channel, parent: parent} do
      counts = Chat.unread_thread_counts_for_channel(user.id, channel.id)
      # No thread_read exists yet, so all replies are unread
      assert Map.get(counts, parent.id, 0) >= 1
    end

    test "returns 0 after marking read", %{user: user, channel: channel, parent: parent} do
      {:ok, _} = Chat.mark_thread_read(user.id, parent.id)
      counts = Chat.unread_thread_counts_for_channel(user.id, channel.id)
      assert Map.get(counts, parent.id, 0) == 0
    end
  end
end
```

**Step 6: Implement context functions**

Add to `lib/chat_app/chat.ex`:

```elixir
# --- Thread Reads ---

alias ChatApp.Chat.ThreadRead

def mark_thread_read(user_id, parent_message_id) do
  now = DateTime.utc_now() |> DateTime.truncate(:second)

  case Repo.get_by(ThreadRead, user_id: user_id, parent_message_id: parent_message_id) do
    nil ->
      %ThreadRead{user_id: user_id, parent_message_id: parent_message_id}
      |> ThreadRead.changeset(%{last_read_at: now})
      |> Repo.insert()

    existing ->
      existing
      |> ThreadRead.changeset(%{last_read_at: now})
      |> Repo.update()
  end
end

def unread_thread_counts_for_channel(user_id, channel_id) do
  from(m in Message,
    join: parent in Message, on: m.reply_to_id == parent.id,
    left_join: tr in ThreadRead,
      on: tr.parent_message_id == m.reply_to_id and tr.user_id == ^user_id,
    where: parent.channel_id == ^channel_id,
    where: is_nil(tr.last_read_at) or m.inserted_at > tr.last_read_at,
    group_by: m.reply_to_id,
    select: {m.reply_to_id, count(m.id)}
  )
  |> Repo.all()
  |> Map.new()
end
```

**Step 7: Run tests**

Run: `source .envrc && mix test test/chat_app/chat/thread_read_test.exs`
Expected: All pass.

**Step 8: Commit**

```bash
git add lib/chat_app/chat/thread_read.ex lib/chat_app/chat.ex test/chat_app/chat/thread_read_test.exs priv/repo/migrations/*_create_thread_reads.exs
git commit -m "feat: add ThreadRead schema and unread thread tracking functions"
```

---

## Task 8: Thread Unread UI & Open Thread Auto-Mark

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (load thread unread counts, mark on open)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:783-794` (update reply count badge)

**Step 1: Load thread unread counts on channel load**

In `chat_live.ex`, where `reply_counts` is loaded (around line 176), add:

```elixir
thread_unread_counts = Chat.unread_thread_counts_for_channel(user.id, channel.id)
```

Add to assigns: `|> assign(:thread_unread_counts, thread_unread_counts)`

**Step 2: Mark thread read on open**

In the `open_thread` handler (line 533), add after loading the thread:

```elixir
Chat.mark_thread_read(socket.assigns.current_scope.user.id, parent.id)
thread_unread_counts = Map.delete(socket.assigns.thread_unread_counts, parent.id)
```

Add to assigns: `|> assign(:thread_unread_counts, thread_unread_counts)`

**Step 3: Update reply count badge in template**

At lines 783-794 in `chat_live.html.heex`, modify the reply count badge to show unread indicator:

```heex
<button :if={Map.get(@reply_counts, message.id, 0) > 0}
        phx-click="open_thread" phx-value-id={message.id}
        class={[
          "text-xs mt-1 px-2 py-0.5 rounded-md flex items-center gap-1",
          if(Map.get(@thread_unread_counts, message.id, 0) > 0,
            do: "bg-flint-ember/20 text-flint-ember font-semibold",
            else: "text-flint-text-secondary hover:text-flint-text-primary hover:bg-flint-channel/50"
          )
        ]}>
  <.icon name="hero-chat-bubble-left" class="w-3 h-3" />
  {Map.get(@reply_counts, message.id)} {if Map.get(@reply_counts, message.id) == 1, do: "reply", else: "replies"}
  <span :if={Map.get(@thread_unread_counts, message.id, 0) > 0}
        class="w-2 h-2 bg-flint-ember rounded-full" />
</button>
```

**Step 4: Update thread unread on new reply (PubSub handler)**

In the new message handler (around line 1064), when a reply arrives and the thread is not open:

```elixir
# If the reply's parent thread is NOT currently open, increment thread unread
thread_unread_counts =
  if message.reply_to_id && socket.assigns.thread_parent?.id != message.reply_to_id do
    Map.update(socket.assigns.thread_unread_counts, message.reply_to_id, 1, &(&1 + 1))
  else
    socket.assigns.thread_unread_counts
  end
```

**Step 5: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add thread unread badges and auto-mark-read on open"
```

---

## Task 9: Jump to Reply

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:673-684` (make quoted reply clickable)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (add colocated JS hook for scroll-to)
- Modify: `assets/css/app.css` (add highlight-flash animation)

**Step 1: Add scroll-to-message colocated hook**

Add a new colocated hook in `chat_live.html.heex` (alongside existing hooks):

```heex
<div id="scroll-to-helper" phx-hook=".ScrollToMessage" />
<script :type={Phoenix.LiveView.ColocatedHook} name=".ScrollToMessage">
export default {
  mounted() {
    window.addEventListener("scroll-to-message", (e) => {
      const messageId = e.detail.id
      const el = document.getElementById(`messages-${messageId}`)
      if (el) {
        el.scrollIntoView({ behavior: "smooth", block: "center" })
        el.classList.add("message-highlight")
        setTimeout(() => el.classList.remove("message-highlight"), 1500)
      }
    })
  }
}
</script>
```

**Step 2: Make quoted reply clickable**

At lines 673-684, wrap the quoted reply display in a clickable element:

```heex
<div :if={message.reply_to}
     class="text-xs text-flint-text-secondary mb-1 flex items-center gap-1 cursor-pointer hover:text-flint-text-primary"
     phx-click={JS.dispatch("scroll-to-message", detail: %{id: "messages-#{message.reply_to_id}"})}>
  <.icon name="hero-arrow-turn-up-left" class="w-3 h-3 rotate-180" />
  <span class="font-semibold">{message.reply_to.user.username || message.reply_to.user.email}</span>
  <span class="truncate max-w-[200px]">{message.reply_to.content}</span>
</div>
```

Note: The JS.dispatch sends the DOM id. The hook reads `e.detail.id` and scrolls to that element.

**Step 3: Add CSS animation**

Add to `assets/css/app.css`:

```css
@keyframes highlight-flash {
  0% { background-color: rgb(232 97 60 / 0.3); }
  100% { background-color: transparent; }
}
.message-highlight {
  animation: highlight-flash 1.5s ease-out;
}
```

**Step 4: Test manually**

1. Send a message, reply to it
2. Scroll away from the original message
3. Click the quoted reply on the reply message
4. Verify it scrolls to the original and flashes ember

**Step 5: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex assets/css/app.css
git commit -m "feat: add jump-to-reply with scroll and highlight animation"
```

---

## Task 10: Search Date Range Filter

**Files:**
- Modify: `lib/chat_app/chat.ex:380-401` (add date_from/date_to to search_messages)
- Modify: `lib/chat_app_web/live/chat_live.ex:559-592` (parse date params)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:1556-1655` (add date inputs to search modal)

**Step 1: Update `Chat.search_messages/3`**

Add date filtering to the function at line 380:

```elixir
def search_messages(server_id, query, opts \\ []) do
  channel_id = Keyword.get(opts, :channel_id)
  user_id = Keyword.get(opts, :user_id)
  date_from = Keyword.get(opts, :date_from)
  date_to = Keyword.get(opts, :date_to)
  limit = Keyword.get(opts, :limit, 25)
  search_term = "%#{sanitize_like(query)}%"

  from(m in Message,
    join: c in Channel, on: c.id == m.channel_id,
    where: c.server_id == ^server_id,
    where: ilike(m.content, ^search_term),
    order_by: [desc: m.inserted_at],
    limit: ^limit,
    preload: [:user, :reactions, :channel, reply_to: :user]
  )
  |> maybe_filter_channel(channel_id)
  |> maybe_filter_user(user_id)
  |> maybe_filter_date_from(date_from)
  |> maybe_filter_date_to(date_to)
  |> Repo.all()
end

defp maybe_filter_date_from(query, nil), do: query
defp maybe_filter_date_from(query, ""), do: query
defp maybe_filter_date_from(query, date_str) do
  case Date.from_iso8601(date_str) do
    {:ok, date} ->
      datetime = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
      from(m in query, where: m.inserted_at >= ^datetime)
    _ -> query
  end
end

defp maybe_filter_date_to(query, nil), do: query
defp maybe_filter_date_to(query, ""), do: query
defp maybe_filter_date_to(query, date_str) do
  case Date.from_iso8601(date_str) do
    {:ok, date} ->
      datetime = DateTime.new!(date, ~T[23:59:59], "Etc/UTC")
      from(m in query, where: m.inserted_at <= ^datetime)
    _ -> query
  end
end
```

**Step 2: Update search event handler**

In `chat_live.ex`, the `search_messages` handler (line 559), parse date params:

```elixir
date_from = Map.get(params, "date_from", "")
date_to = Map.get(params, "date_to", "")

results = Chat.search_messages(server.id, query,
  channel_id: channel_id,
  user_id: user_id,
  date_from: date_from,
  date_to: date_to
)
```

**Step 3: Add date inputs to search modal**

In `chat_live.html.heex`, in the search modal (around line 1600, after the user filter dropdown), add:

```heex
<div class="flex gap-2 mt-2">
  <div class="flex-1">
    <label class="text-xs text-flint-muted mb-1 block">From</label>
    <input type="date" name="date_from" value={@search_date_from || ""}
           class="w-full bg-flint-server text-sm text-flint-text-primary border border-flint-channel rounded px-2 py-1" />
  </div>
  <div class="flex-1">
    <label class="text-xs text-flint-muted mb-1 block">To</label>
    <input type="date" name="date_to" value={@search_date_to || ""}
           class="w-full bg-flint-server text-sm text-flint-text-primary border border-flint-channel rounded px-2 py-1" />
  </div>
</div>
```

Add assigns: `:search_date_from` and `:search_date_to` (default nil, set in search handler).

**Step 4: Commit**

```bash
git add lib/chat_app/chat.ex lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add date range filter to search"
```

---

## Task 11: Search Highlight Matched Text

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (add `highlight_match/2` helper)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:1619-1652` (use helper in search results)
- Modify: `assets/css/app.css` (add mark styling)

**Step 1: Add highlight helper**

In `chat_live.ex`, add a private helper:

```elixir
defp highlight_match(content, nil), do: content
defp highlight_match(content, ""), do: content
defp highlight_match(content, query) do
  escaped_content = Phoenix.HTML.html_escape(content) |> Phoenix.HTML.safe_to_string()
  escaped_query = Phoenix.HTML.html_escape(query) |> Phoenix.HTML.safe_to_string()

  escaped_content
  |> String.split(~r/#{Regex.escape(escaped_query)}/i, include_captures: true)
  |> Enum.map(fn part ->
    if String.downcase(part) == String.downcase(escaped_query) do
      "<mark>#{part}</mark>"
    else
      part
    end
  end)
  |> Enum.join()
  |> Phoenix.HTML.raw()
end
```

Expose it to the template by making it `def` or adding it to the template assigns.

**Step 2: Use in search results template**

In the search results (around line 1619-1652), replace the plain content display with:

```heex
<p class="text-sm text-flint-text-secondary mt-1 line-clamp-2">
  {highlight_match(result.content, @search_query)}
</p>
```

**Step 3: Add mark styling to app.css**

```css
mark {
  background-color: rgb(232 97 60 / 0.3);
  color: inherit;
  border-radius: 2px;
  padding: 0 2px;
}
```

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex assets/css/app.css
git commit -m "feat: highlight matched text in search results"
```

---

## Task 12: Presence Count on Server List

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (compute server online counts)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:22-61` (add badge to server icons)

**Step 1: Compute online counts**

In `chat_live.ex`, in the mount function or wherever servers are loaded, compute online counts:

```elixir
server_online_counts =
  socket.assigns.servers
  |> Enum.map(fn server ->
    count = ChatAppWeb.Presence.list("presence:server:#{server.id}") |> map_size()
    {server.id, count}
  end)
  |> Map.new()
```

Add to assigns: `|> assign(:server_online_counts, server_online_counts)`

**Step 2: Update on presence diff**

In the presence_diff handler (line 1243), update the count for the affected server:

```elixir
# After existing presence handling, update the server online count
server_online_counts =
  Map.put(
    socket.assigns.server_online_counts,
    socket.assigns.server.id,
    ChatAppWeb.Presence.list("presence:server:#{socket.assigns.server.id}") |> map_size()
  )

|> assign(:server_online_counts, server_online_counts)
```

**Step 3: Add badge to server icons in sidebar**

In `chat_live.html.heex` (lines 22-61), the server icon list, add a green badge:

```heex
<div :for={server <- @servers} class="relative group">
  <.link navigate={~p"/chat/servers/#{server.id}"}
         class={[
           "w-12 h-12 rounded-2xl flex items-center justify-center text-lg font-bold transition-all hover:rounded-xl",
           if(@server && @server.id == server.id,
             do: "bg-flint-ember text-white rounded-xl",
             else: "bg-flint-channel text-flint-text-secondary hover:bg-flint-ember hover:text-white")
         ]}>
    {String.first(server.name)}
  </.link>

  <%!-- Online count badge --%>
  <span :if={Map.get(@server_online_counts, server.id, 0) > 0}
        class="absolute -bottom-0.5 -right-0.5 bg-flint-green text-white text-[10px] font-bold rounded-full min-w-[1rem] h-4 flex items-center justify-center px-1">
    {Map.get(@server_online_counts, server.id, 0)}
  </span>
</div>
```

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add online presence count badge on server icons"
```

---

## Task 13: Run Full Test Suite & Precommit

**Step 1: Run all tests**

Run: `source .envrc && mix test`
Expected: All tests pass.

**Step 2: Run precommit**

Run: `source .envrc && mix precommit`
Fix any formatting or lint issues.

**Step 3: Commit fixes**

```bash
git add -A
git commit -m "fix: resolve lint and formatting issues from Phase 25"
```

---

## Task 14: Manual Integration Testing

**Checklist:**

- [ ] Create server → default "Text Channels" and "Voice Channels" categories appear
- [ ] Create new category → appears in sidebar
- [ ] Reorder categories with up/down arrows
- [ ] Move channel between categories via "Move to..." dropdown
- [ ] Collapse/expand category sections
- [ ] Delete category → channels become uncategorized
- [ ] Set channel to "Muted" → no unread badges, dimmed name
- [ ] Set channel to "Mentions Only" → only @mention badges
- [ ] Set channel back to "All" → normal badge behavior
- [ ] Send reply → thread shows unread dot on reply count badge
- [ ] Open thread → unread dot disappears
- [ ] Click quoted reply → scrolls to original message with ember flash
- [ ] Search with date range → results filtered correctly
- [ ] Search results → matched text highlighted in ember
- [ ] Server icons → green online count badge visible

**Commit any fixes.**

---

## Update Roadmap

After all tasks pass, update `docs/ROADMAP.md`:
- Mark Phase 25 items as `[x]` (except Group DMs which stays `[ ]`)
- Move Group DMs to Phase 26 or a future phase
