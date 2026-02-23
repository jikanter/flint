# Phase 25: Advanced Features & Remaining Deferrals — Design Document

**Date:** 2026-02-22
**Status:** Approved

---

## Summary

Implement 7 features: channel categories with drag-to-reorder, per-channel notification settings, thread unread tracking, jump-to-reply navigation, search date range filter, search result highlighting, and presence count on server icons. Group DMs deferred to a future phase.

## Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Scope | 7 of 8 features | Group DMs deferred — heaviest lift, lowest relative impact |
| Channel categories | Full Discord parity | Named, collapsible, reorder within and between |
| Reorder UX | Arrows + "Move to" dropdown | No new JS deps, matches existing pattern |
| Notification levels | All / Mentions Only / Muted | Matches Discord, covers all use cases |
| Thread read tracking | Auto-mark on open | Simple, matches Discord behavior |
| Jump to reply | Scroll + highlight if in stream | Skip re-fetch for MVP |
| Search highlight | `<mark>` wrapper on matched text | Simple, safe, no library needed |

## 1. Channel Categories

### New Schema: ChannelCategory

```
channel_categories table:
  id          :bigserial (PK)
  name        :string (required, max 100)
  server_id   :references(servers, on_delete: :delete_all)
  position    :integer (default 0)
  timestamps  :utc_datetime

  index: [:server_id, :position]
```

### Channel Schema Change

Add `category_id` FK to channels table (nullable). Uncategorized channels render in a default "Channels" group at the top.

Keep existing `position` field — reinterpreted as position within category.

### Default Behavior

On server creation (inside existing `Ecto.Multi`):
- Create "Text Channels" category (position 0)
- Create "Voice Channels" category (position 1)
- Assign `#general` to "Text Channels" category

### Migration Path

Existing channels get assigned to auto-created categories based on their `type` field. Migration creates categories per server and updates channel `category_id` values.

### UI Behavior

- Each category renders as a collapsible section header (uppercase label, chevron icon)
- Collapse state persisted to localStorage (not server-side)
- Admin/owner: "+" button to create categories, right-click to rename/delete
- Channels within category sorted by `position`
- Up/down arrows for position within category (existing pattern)
- "Move to..." dropdown for changing category assignment (admin only)
- Deleting a category moves its channels to uncategorized

### Context Functions

- `Chat.list_categories/1` — returns categories for a server, ordered by position
- `Chat.create_category/2` — creates category with auto-position
- `Chat.update_category/2` — rename
- `Chat.delete_category/1` — deletes, nullifies channel category_ids
- `Chat.move_category/2` — swap positions between adjacent categories
- `Chat.move_channel_to_category/2` — update channel's category_id

## 2. Notification Settings Per Channel

### New Schema: ChannelNotificationSetting

```
channel_notification_settings table:
  id          :bigserial (PK)
  user_id     :references(users, on_delete: :delete_all)
  channel_id  :references(channels, on_delete: :delete_all)
  level       :string ("all" | "mentions" | "muted")
  timestamps  :utc_datetime

  unique index: [:user_id, :channel_id]
```

### Defaults

No row = "all" (hear everything). Only create rows when user changes from default.

### Effect on Unread Counts

- `"all"`: White dot for unread, red badge for mentions (current behavior)
- `"mentions"`: Only red badge for @mentions, no white dot for regular messages
- `"muted"`: No badge at all, channel name dimmed in sidebar

### Effect on Browser Notifications

- `"all"`: Notify on all messages from other channels (current behavior)
- `"mentions"`: Only notify on @mentions
- `"muted"`: No notifications

### UI

Right-click channel name (or bell icon on hover) → dropdown with three options. Active option has a checkmark. Bell icon shows slash overlay when muted.

### Context Functions

- `Chat.get_notification_setting/2` — returns level for user+channel (default "all")
- `Chat.set_notification_setting/3` — upsert setting
- `Chat.notification_settings_for_server/2` — returns map {channel_id => level} for preloading
- Modify `Chat.unread_counts_for_server/2` to respect notification levels
- Modify `Chat.mention_counts_for_server/2` to exclude muted channels

## 3. Thread Unread Tracking

### New Schema: ThreadRead

```
thread_reads table:
  id                  :bigserial (PK)
  user_id             :references(users, on_delete: :delete_all)
  parent_message_id   :references(messages, on_delete: :delete_all)
  last_read_at        :utc_datetime
  timestamps          :utc_datetime

  unique index: [:user_id, :parent_message_id]
```

### Tracking Logic

- Open thread panel → upsert ThreadRead with `last_read_at = now()`
- New replies after `last_read_at` count as unread

### Unread Badge

Existing reply count badge (e.g. "3 replies") gains unread indicator:
- Thread has unread: blue/ember highlight on badge + small dot
- Thread fully read: current muted style

### Context Functions

- `Chat.mark_thread_read/2` — upsert ThreadRead
- `Chat.unread_thread_counts_for_channel/2` — returns map {parent_message_id => unread_count}
- Called on channel load + on open_thread event

## 4. Jump to Reply

### Behavior

Click the quoted reply context above a message → scroll to the original message.

### Implementation

- If original message is in the current LiveView stream: `JS.dispatch("scroll-to-message", detail: %{id: msg_id})`
- Colocated JS hook listens for `scroll-to-message` custom event
- Scrolls to element + applies CSS highlight animation (brief ember flash, 1.5s fade)
- If message is not in stream: no action for MVP (message may have scrolled out of loaded window)

### CSS

```css
@keyframes highlight-flash {
  0% { background-color: rgb(232 97 60 / 0.3); }
  100% { background-color: transparent; }
}
.message-highlight { animation: highlight-flash 1.5s ease-out; }
```

## 5. Search: Date Range Filter

### UI Changes

Add "From" and "To" date inputs below existing channel/user filter dropdowns in search modal.

Uses `<.input type="date" />` from core_components.

### Query Changes

`Chat.search_messages/3` gains `:date_from` and `:date_to` opts:
- `date_from`: `where: m.inserted_at >= ^date_from`
- `date_to`: `where: m.inserted_at <= ^date_to` (end of day: append T23:59:59)

### Event Handler

`search_messages` handler parses date strings from form params, passes to search function.

## 6. Search: Highlight Matched Text

### Implementation

Helper function `highlight_match(content, query)`:
1. HTML-escape the content
2. Split on query (case-insensitive)
3. Wrap matched segments in `<mark>` tags
4. Return as `Phoenix.HTML.raw/1`

### CSS

```
mark { background-color: rgb(232 97 60 / 0.3); color: inherit; border-radius: 2px; padding: 0 2px; }
```

### Safety

Content is HTML-escaped before wrapping, so `raw/1` is safe.

## 7. Presence Count on Server List

### Implementation

Each server icon in the sidebar gains a small badge showing online member count.

### Data Source

Already tracked: `Presence.list("presence:server:#{server_id}")` returns online users.

### Socket Assign

New assign `:server_online_counts` — map of `{server_id => count}`, updated on presence_diff events.

### UI

Small green pill badge at bottom-right of server icon. Shows count (e.g. "3", "12"). Hidden when count is 0.

## New Dependencies

None. All features use existing libraries (Ecto, Phoenix, Tailwind).

## New Database Tables

1. `channel_categories` — for channel grouping
2. `channel_notification_settings` — for per-channel notification preferences
3. `thread_reads` — for thread unread tracking

## Schema Modifications

1. `channels` — add `category_id` FK (nullable)
