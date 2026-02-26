# Phase 31: Core UX Parity

**Goal:** Close the UX gaps Discord users would immediately notice.

**Dependencies:** None (can run in parallel with Phase 30)

---

## 31A: Navigation & Keyboard

### 31A.1: Keyboard shortcuts system

**Create:**
- `assets/js/keyboard-shortcuts.js` — JS hook: global `keydown` listener. Binds: `Ctrl/Cmd+K` → push event `open_quick_switcher`, `Esc` → close modals / push `mark_channel_read`, `Up` in empty input → push `edit_last_message`, `?` → toggle help modal

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — handle events: `open_quick_switcher`, `mark_channel_read`, `edit_last_message`
- `lib/chat_app_web/live/chat_live.html.heex` — add `phx-hook="KeyboardShortcuts"` to root div; add shortcuts help modal (table of all bindings)

**Done when:**
- [ ] `Cmd+K` / `Ctrl+K` opens quick switcher (or placeholder modal)
- [ ] `Esc` closes any open modal
- [ ] `Up` arrow in empty message input enters edit mode on last message
- [ ] `?` shows keyboard shortcuts help modal
- [ ] Shortcuts do not fire when typing in inputs/editors

---

### 31A.2: Quick Switcher (Cmd+K)

**Create:**
- Quick switcher modal component in `lib/chat_app_web/live/chat_live.html.heex` — searchable list of channels, servers, DMs, users; fuzzy client-side filter; arrow keys + Enter navigation

**Modify:**
- `lib/chat_app/chat.ex` — add `quick_search/2` returning channels + servers + users matching query for the current user
- `lib/chat_app_web/live/chat_live.ex` — `handle_event("quick_switch_to", %{"type" => type, "id" => id})` navigates to selected item

**Done when:**
- [ ] `Cmd+K` opens modal with search input focused
- [ ] Typing filters results across channels, servers, DMs, and users
- [ ] Recent items appear when search is empty
- [ ] Arrow keys navigate, Enter selects, Esc closes
- [ ] Selecting a channel navigates to it; selecting a user opens DM

---

### 31A.3: Context menus (right-click)

**Create:**
- `assets/js/context-menu.js` — JS hook: captures `contextmenu` event, positions a dropdown, pushes event with target type + id to LiveView

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — context menu component (positioned div, hidden by default); message menu items: Reply, Edit (own), Delete, Pin, Copy Text, Report; channel menu items: Mark as Read, Mute, Edit, Delete; user menu items: Profile, DM, Block, Kick, Ban, Assign Role
- `lib/chat_app_web/live/chat_live.ex` — `handle_event("context_menu", %{"type" => "message", "id" => id})` etc.; permission-based item visibility

**Done when:**
- [ ] Right-click on message shows context menu with appropriate actions
- [ ] Right-click on channel in sidebar shows channel context menu
- [ ] Right-click on user in member list shows user context menu
- [ ] Menu items respect user permissions (edit own messages only, admin actions for admins)
- [ ] Clicking outside or pressing Esc closes menu

---

### 31A.4: Mark channel/server as read

**Modify:**
- `lib/chat_app/chat.ex` — add `mark_channel_read/2` (existing), `mark_server_read/2` (updates all channel_reads for user in server to `now`)
- `lib/chat_app_web/live/chat_live.ex` — `handle_event("mark_channel_read", ...)`, `handle_event("mark_server_read", ...)`; integrate with context menu and Esc shortcut

**Done when:**
- [ ] Right-click channel → "Mark as Read" clears unread indicator
- [ ] Right-click server → "Mark All as Read" clears all channel unreads in that server
- [ ] `Esc` on current channel marks it as read

---

## 31B: Channel Organization

### 31B.5: Channel categories

**Schema:** `channel_categories` table + `category_id` FK on `channels`
- `channel_categories`:
  - `id` bigserial PK
  - `server_id` references `servers(id)` ON DELETE CASCADE
  - `name` string NOT NULL
  - `position` integer NOT NULL default 0
  - timestamps
- Migration: add `category_id` (nullable) references `channel_categories(id)` to `channels`

**Create:**
- `lib/chat_app/chat/channel_category.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_channel_categories.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_category/2`, `update_category/2`, `delete_category/1`, `list_categories/1`; modify `list_channels/1` to group by category
- `lib/chat_app_web/live/chat_live.html.heex` — sidebar renders channels grouped under collapsible category headers; uncategorized channels at top; category create/edit/delete UI in server settings

**Done when:**
- [ ] Server admin can create, rename, reorder, and delete categories
- [ ] Channels appear grouped under their category in sidebar
- [ ] Categories are collapsible (state persisted client-side)
- [ ] Channels without a category appear at the top
- [ ] Admin can drag channels between categories

---

### 31B.6: Per-channel permission overrides

**Schema:** `channel_overrides` table
- `id` bigserial PK
- `channel_id` references `channels(id)` ON DELETE CASCADE
- `role_id` references `roles(id)` ON DELETE CASCADE (nullable)
- `user_id` references `users(id)` ON DELETE CASCADE (nullable)
- `allow` integer NOT NULL default 0 (permission bitfield)
- `deny` integer NOT NULL default 0 (permission bitfield)
- check constraint: exactly one of role_id/user_id is set
- unique index on `[:channel_id, :role_id]` and `[:channel_id, :user_id]`
- timestamps

**Create:**
- `lib/chat_app/chat/channel_override.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_channel_overrides.exs`

**Modify:**
- `lib/chat_app/permissions.ex` — add `effective_permissions/3` (user, server, channel) computing `(role_perms & ~deny) | allow` with override lookup
- `lib/chat_app/chat.ex` — filter channel visibility in `list_channels/1` based on effective permissions (deny read = hidden)
- `lib/chat_app_web/live/chat_live.html.heex` — channel settings panel: override management per role/user with allow/deny toggles

**Done when:**
- [ ] Admin can set permission overrides per role or per user on a channel
- [ ] Denying "read" permission hides the channel from that role/user
- [ ] Allowing "send" while denying at server level works correctly
- [ ] Private channels (deny @everyone read, allow specific role) function correctly
- [ ] Test: effective permission calculation with overrides

---

### 31B.7: Slow mode

**Schema:** `slowmode_seconds` integer on `channels` table (default 0 = off)

**Modify:**
- `lib/chat_app/chat/channel.ex` — add `slowmode_seconds` field (valid values: 0, 5, 10, 30, 60, 120, 300, 600)
- `lib/chat_app_web/live/chat_live.ex` — track last message time per user per channel in assigns or ETS; reject messages before cooldown; admin bypass; show countdown timer in message input area
- `lib/chat_app_web/live/chat_live.html.heex` — slow mode dropdown in channel settings; countdown display below message input
- `priv/repo/migrations/TIMESTAMP_add_slowmode_to_channels.exs`

**Done when:**
- [ ] Admin can enable slow mode with a chosen interval
- [ ] Users see countdown timer after sending a message
- [ ] Messages sent before cooldown expires are rejected
- [ ] Admins/moderators bypass slow mode
- [ ] Setting to 0 disables slow mode

---

### 31B.8: Per-channel notification controls

**Schema:** `channel_notification_settings` table
- `id` bigserial PK
- `user_id` references `users(id)` ON DELETE CASCADE
- `channel_id` references `channels(id)` ON DELETE CASCADE
- `level` string default `"all"` (`all` / `mentions` / `none`)
- unique index on `[:user_id, :channel_id]`
- timestamps

**Create:**
- `lib/chat_app/chat/channel_notification_setting.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_channel_notification_settings.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `get_notification_level/2`, `set_notification_level/3`
- `lib/chat_app_web/live/chat_live.ex` — respect notification level when dispatching browser notifications
- `lib/chat_app_web/live/chat_live.html.heex` — notification bell dropdown in channel header (All / Mentions Only / None)

**Done when:**
- [ ] User can set per-channel notification level via channel header dropdown
- [ ] "None" suppresses all notifications for that channel
- [ ] "Mentions" only notifies on @mention
- [ ] Default is "All" (current behavior)

---

## 31C: Message Experience

### 31C.9: Message timestamp grouping

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — compare each message's `user_id` and `inserted_at` with previous message; if same user and within 5 minutes, render compact (no avatar, no username, timestamp on hover only); else render full header; insert date separator `<div>` between messages on different days; use relative timestamps ("Today at 3:42 PM", "Yesterday at...", full date for older)

**Done when:**
- [ ] Consecutive messages from same user within 5min show compact (no avatar/name)
- [ ] Hovering compact message shows timestamp
- [ ] Date separators appear between days ("February 26, 2026")
- [ ] Timestamps show relative format (Today/Yesterday/full date)

---

### 31C.10: Syntax highlighting in code blocks

**Deps:** `npm install highlight.js` in `assets/`

**Create:**
- `assets/js/code-highlight.js` — JS hook: on mount and update, find all `pre > code` elements with language class, apply `hljs.highlightElement()`. Lazy-load highlight.js on first code block.

**Modify:**
- `lib/chat_app/chat/markdown.ex` — ensure fenced code blocks with language (` ```elixir `) render as `<pre><code class="language-elixir">`
- `lib/chat_app_web/live/chat_live.html.heex` — add `phx-hook="CodeHighlight"` to messages container
- `assets/css/app.css` — import highlight.js theme (dark, Flint-compatible)

**Done when:**
- [ ] Code blocks with language hints are syntax-highlighted
- [ ] Supported languages: elixir, javascript, python, rust, sql, html, css, json, bash
- [ ] Code blocks without language hint render as plain monospace
- [ ] Highlighting applies to new messages received in real-time

---

### 31C.11: Spoiler tags

**Modify:**
- `lib/chat_app/chat/markdown.ex` — add regex to convert `||text||` to `<span class="spoiler" onclick="this.classList.toggle('revealed')">text</span>`
- `assets/css/app.css` — `.spoiler { background: var(--flint-bg); color: transparent; border-radius: 4px; cursor: pointer; } .spoiler.revealed { color: inherit; background: var(--flint-bg-hover); }`

**Done when:**
- [ ] `||spoiler text||` renders as blurred/hidden inline span
- [ ] Clicking reveals the text
- [ ] Clicking again re-hides it
- [ ] Works inside other markdown formatting

---

### 31C.12: Jump to reply navigation

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — make reply quote block a `<button>` with `phx-click={JS.dispatch("scroll-to-message", detail: %{id: "messages-#{message.reply_to_id}"})}` and hover styles
- `assets/js/app.js` (or new hook) — `scroll-to-message` event handler: find element by id, `scrollIntoView({behavior: "smooth", block: "center"})`, add flash highlight class (1s yellow bg fade)

**Done when:**
- [ ] Clicking a reply quote scrolls to the original message
- [ ] Original message flashes briefly to draw attention
- [ ] If original message is outside loaded window, gracefully handles (no crash)

---

## 31D: Search & Accessibility

### 31D.13: Full-text search upgrade

**Schema:** Add `search_vector` tsvector column to `messages` table with GIN index

**Create:**
- `priv/repo/migrations/TIMESTAMP_add_search_vector_to_messages.exs` — add column, GIN index, trigger to auto-update on insert/update

**Modify:**
- `lib/chat_app/chat.ex` — rewrite `search_messages/3`: parse query string for operators (`from:username`, `in:channel`, `has:file`, `has:link`, `before:2026-01-01`, `after:2026-01-01`); use `to_tsquery` for free text; wrap matched terms in `ts_headline` for highlighting
- `lib/chat_app_web/live/chat_live.html.heex` — search modal: operator hints, date pickers for before/after, highlight matches with `<mark>` in results

**Done when:**
- [ ] Free text search uses tsvector (faster, handles stemming)
- [ ] `from:username` filters by message author
- [ ] `in:channel-name` filters by channel
- [ ] `has:file` filters messages with attachments
- [ ] `before:` and `after:` filter by date
- [ ] Matched terms are highlighted in results
- [ ] Test: query parsing returns correct filters

---

### 31D.14-15: Search date range + highlight

Covered by 31D.13 above (consolidated).

---

### 31D.16: Accessibility pass

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — add ARIA: `role="navigation"` on sidebar, `role="list"` on channel list, `role="log"` + `aria-live="polite"` on message stream, `role="article"` on each message; add `aria-label` to icon-only buttons
- `lib/chat_app_web/components/core_components.ex` — add focus trap to modal component (tab cycles within modal); add `aria-modal="true"`, `role="dialog"`
- `assets/css/app.css` — add `:focus-visible` outlines (2px solid ember orange); add `.sr-only` utility class
- `lib/chat_app_web/components/layouts/root.html.heex` — add skip-to-content link

**Done when:**
- [ ] Screen reader can navigate sidebar, channels, messages
- [ ] Tab focus is trapped within open modals
- [ ] Skip-to-content link present and functional
- [ ] All icon-only buttons have aria-labels
- [ ] New messages announced via aria-live region
- [ ] Focus-visible outlines visible on keyboard navigation

---

### 31D.17: Presence count on server list

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — track online count per server from Presence; include in assigns
- `lib/chat_app_web/live/chat_live.html.heex` — show online count badge on server icons in sidebar (small green number)

**Done when:**
- [ ] Each server icon shows online member count
- [ ] Count updates in real-time as users join/leave

---

### 31D.18: Active talking indicator

**Modify:**
- `lib/chat_app_web/live/chat_live.html.heex` — in voice channel user list, add green ring animation class when user is speaking
- `assets/js/rich-editor.js` or VoiceChat hook — broadcast VAD state to server; server relays speaking state via Presence meta

**Done when:**
- [ ] Users currently speaking in voice have visible green ring animation
- [ ] Indicator updates in real-time based on VAD

---

### 31D.19: Thread unread tracking

**Schema:** Extend `channel_reads` or new `thread_reads` table
- `thread_reads`: `user_id`, `parent_message_id`, `last_read_at` utc_datetime, unique index on `[:user_id, :parent_message_id]`

**Modify:**
- `lib/chat_app/chat.ex` — `mark_thread_read/2`, `thread_unread_count/2`
- `lib/chat_app_web/live/chat_live.ex` — mark thread read when panel opens; show unread badge on thread reply count indicator

**Done when:**
- [ ] Threads with unread replies show badge
- [ ] Opening thread panel marks it as read
- [ ] New replies increment unread count for users not viewing the thread

---

### 31D.20: Theme toggle (dark/light)

**Modify:**
- `assets/css/app.css` — define light theme CSS custom properties under `[data-theme="light"]`; keep current values under `[data-theme="dark"]`
- `lib/chat_app_web/components/layouts/root.html.heex` — set `data-theme` attribute from user preference (cookie or assign)
- `lib/chat_app_web/live/chat_live.html.heex` — theme toggle in user settings area
- `lib/chat_app/accounts/user.ex` — add `theme` string field (default `"dark"`)

**Done when:**
- [ ] User can toggle between dark and light themes in settings
- [ ] Light theme has appropriate contrast and readability
- [ ] Preference persists across sessions
- [ ] System preference (`prefers-color-scheme`) used as default for new users
