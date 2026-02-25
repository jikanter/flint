# Phase 25A: Quick Wins & Polish — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement 4 deferred low-complexity features: jump-to-reply navigation, search date range filter, search result text highlighting, and online presence count on server icons.

**Architecture:** All changes are additive — no schema migrations for tasks 1-3, one small template + context change for task 4. Search improvements extend the existing `Chat.search_messages/3` function and template. Jump-to-reply uses client-side JS scrolling. Presence count leverages existing `Presence.list/1`.

**Tech Stack:** Phoenix LiveView, Ecto queries, Tailwind CSS, client-side JS (scroll + highlight).

---

## Task 1: Jump to Reply Navigation

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (lines 874-885, reply quote rendering)

**Step 1: Make the reply quote clickable**

In `lib/chat_app_web/live/chat_live.html.heex`, replace the reply quote block (lines 874-885):

```heex
<%!-- Reply context (quoted original) --%>
<%= if message.reply_to && message.reply_to.user do %>
  <div class="flex items-center gap-1.5 text-xs text-flint-muted mb-0.5">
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

With:

```heex
<%!-- Reply context (quoted original — clickable to scroll to original) --%>
<%= if message.reply_to && message.reply_to.user do %>
  <button
    phx-click={
      JS.dispatch("scroll-to-message", detail: %{id: "messages-#{message.reply_to_id}"})
    }
    class="flex items-center gap-1.5 text-xs text-flint-muted mb-0.5 cursor-pointer hover:text-flint-text transition-colors group"
  >
    <.icon name="hero-arrow-uturn-left" class="size-3" />
    <span class="font-medium text-flint-text">
      {message.reply_to.user.username || message.reply_to.user.email}
    </span>
    <span class="truncate max-w-xs opacity-70 group-hover:opacity-100">
      {message.reply_to.content || "attachment"}
    </span>
  </button>
<% end %>
```

**Step 2: Add the scroll-to-message JS handler**

In `lib/chat_app_web/live/chat_live.html.heex`, find the `<script>` block in the page (near the bottom where other inline scripts live, e.g. after the VoiceChat hook). Add a new inline script:

```html
<script>
  // Jump-to-reply: scroll to the original message and briefly highlight it
  document.addEventListener("scroll-to-message", (e) => {
    const targetId = e.detail.id
    const el = document.getElementById(targetId)
    if (el) {
      el.scrollIntoView({ behavior: "smooth", block: "center" })
      el.classList.add("bg-flint-ember/20")
      setTimeout(() => el.classList.remove("bg-flint-ember/20"), 2000)
    }
  })
</script>
```

**Step 3: Manually verify**

Start server: `source .envrc && mix phx.server`
1. Reply to a message in a channel
2. Click the reply quote on the new message
3. Verify it scrolls to the original message and highlights it briefly

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add jump-to-reply navigation (click reply quote to scroll to original)"
```

---

## Task 2: Search Date Range Filter

**Files:**
- Modify: `lib/chat_app/chat.ex` (lines 442-465, `search_messages/3`)
- Modify: `lib/chat_app_web/live/chat_live.ex` (lines 689-721, search event handler, plus mount assigns)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (lines 1972-1987, search form filters)
- Test: `test/chat_app/chat/search_date_range_test.exs`

**Step 1: Write the failing test**

Create `test/chat_app/chat/search_date_range_test.exs`:

```elixir
defmodule ChatApp.Chat.SearchDateRangeTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Chat, Accounts}

  setup do
    {:ok, user} = Accounts.register_user(%{email: "test@example.com", password: "validpassword123"})
    {:ok, server} = Chat.create_server(%{name: "Test Server"}, user)
    channel = hd(Chat.list_channels(server.id))

    # Create messages at different times
    {:ok, old_msg} =
      Chat.create_message(%{content: "old searchable message"}, channel, user)

    # Manually backdate it
    old_time = ~U[2025-01-15 12:00:00Z]

    ChatApp.Repo.update_all(
      from(m in Chat.Message, where: m.id == ^old_msg.id),
      set: [inserted_at: old_time]
    )

    {:ok, new_msg} =
      Chat.create_message(%{content: "new searchable message"}, channel, user)

    %{server: server, channel: channel, user: user, old_msg: old_msg, new_msg: new_msg}
  end

  test "filters messages by from_date", %{server: server} do
    results = Chat.search_messages(server.id, "searchable", from_date: ~D[2026-01-01])
    assert length(results) == 1
    assert hd(results).content =~ "new"
  end

  test "filters messages by to_date", %{server: server} do
    results = Chat.search_messages(server.id, "searchable", to_date: ~D[2025-12-31])
    assert length(results) == 1
    assert hd(results).content =~ "old"
  end

  test "filters messages by both from_date and to_date", %{server: server} do
    results =
      Chat.search_messages(server.id, "searchable",
        from_date: ~D[2025-01-01],
        to_date: ~D[2025-12-31]
      )

    assert length(results) == 1
    assert hd(results).content =~ "old"
  end

  test "returns all results when no date filter", %{server: server} do
    results = Chat.search_messages(server.id, "searchable")
    assert length(results) == 2
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/chat/search_date_range_test.exs`
Expected: FAIL — tests that use `from_date`/`to_date` options return wrong counts (options are ignored).

**Step 3: Add date filter to search_messages**

In `lib/chat_app/chat.ex`, update `search_messages/3` (lines 442-465). Add `from_date` and `to_date` option parsing and filter functions:

Replace the function:

```elixir
def search_messages(server_id, query, opts \\ []) do
  channel_id = Keyword.get(opts, :channel_id)
  user_id = Keyword.get(opts, :user_id)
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
  |> Repo.all()
end
```

With:

```elixir
def search_messages(server_id, query, opts \\ []) do
  channel_id = Keyword.get(opts, :channel_id)
  user_id = Keyword.get(opts, :user_id)
  from_date = Keyword.get(opts, :from_date)
  to_date = Keyword.get(opts, :to_date)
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
  |> maybe_filter_from_date(from_date)
  |> maybe_filter_to_date(to_date)
  |> Repo.all()
end
```

Add the filter helpers after the existing `maybe_filter_user` (line 470):

```elixir
defp maybe_filter_from_date(query, nil), do: query

defp maybe_filter_from_date(query, %Date{} = date) do
  datetime = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
  where(query, [m], m.inserted_at >= ^datetime)
end

defp maybe_filter_to_date(query, nil), do: query

defp maybe_filter_to_date(query, %Date{} = date) do
  datetime = DateTime.new!(date, ~T[23:59:59], "Etc/UTC")
  where(query, [m], m.inserted_at <= ^datetime)
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/chat/search_date_range_test.exs`
Expected: All 4 tests pass.

**Step 5: Add date inputs to search UI**

In `lib/chat_app_web/live/chat_live.html.heex`, find the filter `<div class="flex gap-2">` inside the search form (around line 1972). Add date inputs after the existing selects:

Find the closing `</div>` of the filter row (after the user select) and replace the filter div:

```heex
<div class="flex flex-wrap gap-2">
  <select
    name="channel_id"
    class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5 cursor-pointer"
  >
    <option value="">All channels</option>
    <%= for ch <- @channels do %>
      <option value={ch.id} selected={@search_channel_id && @search_channel_id == ch.id}>
        #{ch.name}
      </option>
    <% end %>
  </select>
  <select
    name="user_id"
    class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5 cursor-pointer"
  >
    <option value="">All users</option>
    <%= for m <- @members do %>
      <option
        value={m.user_id}
        selected={@search_user_id && @search_user_id == m.user_id}
      >
        {m.user.username || m.user.email}
      </option>
    <% end %>
  </select>
  <input
    type="date"
    name="from_date"
    value={@search_from_date}
    placeholder="From"
    class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5"
  />
  <input
    type="date"
    name="to_date"
    value={@search_to_date}
    placeholder="To"
    class="text-xs bg-flint-input text-flint-text border-0 rounded px-2 py-1.5"
  />
</div>
```

**Step 6: Update search event handler and assigns**

In `lib/chat_app_web/live/chat_live.ex`, add assigns in mount (after line 52):

```elixir
|> assign(:search_from_date, nil)
|> assign(:search_to_date, nil)
```

Also add these assigns in the `handle_event("open_search", ...)` handler (around line 678):

```elixir
|> assign(:search_from_date, nil)
|> assign(:search_to_date, nil)
```

Update the `handle_event("search_messages", ...)` handler (lines 689-721) to parse date params:

```elixir
def handle_event("search_messages", %{"query" => query} = params, socket) do
  server = socket.assigns.server

  channel_id =
    case params["channel_id"] do
      "" -> nil
      nil -> nil
      id -> String.to_integer(id)
    end

  user_id =
    case params["user_id"] do
      "" -> nil
      nil -> nil
      id -> String.to_integer(id)
    end

  from_date = parse_date_param(params["from_date"])
  to_date = parse_date_param(params["to_date"])

  results =
    if server && String.length(String.trim(query)) >= 2 do
      Chat.search_messages(server.id, query,
        channel_id: channel_id,
        user_id: user_id,
        from_date: from_date,
        to_date: to_date
      )
    else
      []
    end

  {:noreply,
   socket
   |> assign(:search_query, query)
   |> assign(:search_results, results)
   |> assign(:search_channel_id, channel_id)
   |> assign(:search_user_id, user_id)
   |> assign(:search_from_date, params["from_date"])
   |> assign(:search_to_date, params["to_date"])}
end
```

Add the date parsing helper near the other private helpers:

```elixir
defp parse_date_param(nil), do: nil
defp parse_date_param(""), do: nil

defp parse_date_param(date_string) do
  case Date.from_iso8601(date_string) do
    {:ok, date} -> date
    _ -> nil
  end
end
```

**Step 7: Run full test suite**

Run: `source .envrc && mix test`
Expected: All tests pass.

**Step 8: Commit**

```bash
git add lib/chat_app/chat.ex lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex test/chat_app/chat/search_date_range_test.exs
git commit -m "feat: add date range filter to message search"
```

---

## Task 3: Search Highlight Matched Text

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (add highlight helper)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (lines 2007-2010, search result content rendering)

**Step 1: Add highlight helper function**

In `lib/chat_app_web/live/chat_live.ex`, add a private helper:

```elixir
defp highlight_search_match(content, query) when is_binary(content) and is_binary(query) do
  query = String.trim(query)

  if query == "" do
    content
  else
    escaped_query = Regex.escape(query)

    Regex.replace(~r/(#{escaped_query})/iu, content, fn _, match ->
      "<mark class=\"bg-flint-ember/30 text-flint-text rounded px-0.5\">#{Phoenix.HTML.html_escape(match) |> Phoenix.HTML.safe_to_string()}</mark>"
    end)
    |> Phoenix.HTML.raw()
  end
end

defp highlight_search_match(content, _query), do: content
```

**Step 2: Update search result rendering**

In `lib/chat_app_web/live/chat_live.html.heex`, find the search result content line (around line 2010):

```heex
<p class="text-sm text-flint-text break-words">{result.content}</p>
```

Replace with:

```heex
<p class="text-sm text-flint-text break-words">{highlight_search_match(result.content, @search_query)}</p>
```

**Step 3: Manually verify**

1. Open search modal
2. Search for a term that appears in messages
3. Verify matched text is highlighted with ember orange background

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: highlight matched text in search results"
```

---

## Task 4: Presence Count on Server List

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (mount assigns, presence tracking for all servers)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (lines 35-48, server icon rendering)

**Step 1: Add server presence counts to mount**

In `lib/chat_app_web/live/chat_live.ex`, find the mount function. After the line that loads servers (around line 25-26 where `servers = Chat.list_servers_for_user(user.id)`), add a function to get online counts for all servers:

Add a new assign after the existing assigns in mount:

```elixir
|> assign(:server_online_counts, server_online_counts(servers))
```

Add the helper function:

```elixir
defp server_online_counts(servers) do
  Map.new(servers, fn server ->
    count =
      Presence.list("presence:server:#{server.id}")
      |> map_size()

    {server.id, count}
  end)
end
```

**Step 2: Update counts on presence diff**

Find the `handle_info` for presence diff events. Look for where `%Phoenix.Socket.Broadcast{event: "presence_diff"}` is handled. Add an update to `server_online_counts` when the current server's presence changes:

```elixir
def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
  if socket.assigns[:server] do
    topic = "presence:server:#{socket.assigns.server.id}"
    online_ids = presence_user_ids(topic)
    user_statuses = presence_statuses(topic)

    # Update the count for the current server
    server_online_counts =
      Map.put(socket.assigns.server_online_counts, socket.assigns.server.id, MapSet.size(online_ids))

    {:noreply,
     socket
     |> assign(:online_user_ids, online_ids)
     |> assign(:user_statuses, user_statuses)
     |> assign(:server_online_counts, server_online_counts)}
  else
    {:noreply, socket}
  end
end
```

If a presence_diff handler already exists, merge this logic into it rather than creating a duplicate.

**Step 3: Add count badge to server icons**

In `lib/chat_app_web/live/chat_live.html.heex`, update the server icon rendering (lines 35-48). Wrap each server link in a `div` with a count badge:

```heex
<%!-- Server icons --%>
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
    <div
      :if={Map.get(@server_online_counts, server.id, 0) > 0}
      class="absolute -bottom-1 left-1/2 -translate-x-1/2 bg-flint-channel rounded-full px-1.5 py-0 text-[10px] text-flint-muted leading-tight border border-flint-server"
      title={"#{Map.get(@server_online_counts, server.id, 0)} online"}
    >
      {Map.get(@server_online_counts, server.id, 0)}
    </div>
  </div>
<% end %>
```

**Step 4: Manually verify**

1. Log in with one user, check server icons show "1" badge
2. Log in with a second user to the same server, verify count updates to "2"
3. Second user disconnects, verify count drops back to "1"

**Step 5: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add online presence count badge on server icons"
```

---

## Task 5: Run Full Test Suite & Format

**Step 1: Run all tests**

Run: `source .envrc && mix test`
Expected: All tests pass.

**Step 2: Run formatter**

Run: `source .envrc && mix format`

**Step 3: Fix any issues**

Address compilation errors, test failures, formatting issues.

**Step 4: Commit fixes if needed**

```bash
git add -A
git commit -m "fix: resolve test/lint issues from Phase 25A"
```
