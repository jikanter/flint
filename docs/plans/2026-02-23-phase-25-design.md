# Phase 25: Advanced Features & Remaining Deferrals — Design

**Date:** 2026-02-23
**Status:** Approved
**Scope:** 7 features (Group DMs deferred)

---

## 1. Channel Categories

**Schema:** New `channel_categories` table with `name` (string), `position` (integer), `server_id` (FK). Channels table gets a nullable `category_id` FK.

**Sidebar behavior:**
- Categories render as uppercase headers with a chevron toggle (▼/▶)
- Collapse state stored client-side in `localStorage` per user per server
- Text channels grouped under their category; voice channels stay in their own section at the bottom
- Uncategorized channels render under an implicit "Uncategorized" header (or no header if only one category exists)

**CRUD:** Server admins can create, rename, delete, and reorder categories (position field, same pattern as channel reordering). "Move to category" option in the channel right-click context menu.

## 2. Per-Channel Notification Settings

**Schema:** New `notification_settings` table with `level` (string enum: `"all"`, `"mentions"`, `"muted"`), `user_id` (FK), `channel_id` (FK). Unique index on `{user_id, channel_id}`. Default when no record: `"all"`.

**UI:** Right-click context menu on channel names with three options: All Messages, Mentions Only, Muted. Visual indicators: bell-slash icon on muted channels, bell icon on mentions-only.

**Unread impact:**
- Muted: no unread dot, no bold, no badge, no notifications
- Mentions only: only @mention badges and notifications
- All: current behavior

**Desktop notifications:** Filtering happens server-side in LiveView before `push_event`. The Tauri desktop bridge receives no events for filtered messages, so both macOS and Windows notification centers respect the setting with no client-side changes.

## 3. Thread Unread Tracking

**Schema:** New `thread_reads` table with `last_read_at` (utc_datetime), `user_id` (FK), `message_id` (FK to parent message). Unique index on `{user_id, message_id}`.

**Tracking:** `mark_thread_read/2` upserts on thread panel open. `unread_thread_counts_for_channel/2` counts replies after `last_read_at` for threads the user has interacted with (replied to or opened).

**UI:** Blue dot overlay on reply count badge for threads with unread replies. "X new replies" divider in thread panel. No separate notification — channel-level notification covers the underlying message.

## 4. Jump-to-Reply Navigation

**No schema changes.**

**Behavior:** Click the quoted reply context (↩ username: text) to scroll to the original message with a 1.5s amber highlight fade.

**Implementation:**
- `phx-click="jump_to_message"` with `phx-value-id` on reply context div
- If message is in current stream: push JS event to scroll client-side
- If message is outside loaded stream: new `Chat.list_messages_around/2` fetches N messages before/after that ID, reloads stream, then scrolls
- Deleted original: flash "Original message was deleted"

## 5. Search Date Range Filter

**No schema changes.**

Add `:date_from` and `:date_to` opts to `search_messages/3`. Two `type="date"` inputs in the search modal below existing filters. Either field works independently. `date_to` gets end-of-day treatment (`~T[23:59:59]`).

## 6. Search Result Highlighting

**No schema changes.**

View helper wraps case-insensitive matches of query terms in `<mark>` tags with Flint styling (ember orange background at 20% opacity). Applied after HTML escaping, only in search result previews (not in the chat stream).

## 7. Presence Count on Server Icons

**No schema changes.**

Subscribe to `"presence:server:#{id}"` topics for all joined servers on mount. Store `@server_online_counts` map (`server_id => count`). Green badge (`bg-flint-green`, `text-[10px]`) positioned bottom-right on server icons. Hidden when count < 2 (solo).

---

## Migration Summary

| Migration | Table | Changes |
|-----------|-------|---------|
| `create_channel_categories` | `channel_categories` | name, position, server_id FK |
| `add_category_id_to_channels` | `channels` | nullable `category_id` FK |
| `create_notification_settings` | `notification_settings` | level, user_id FK, channel_id FK, unique index |
| `create_thread_reads` | `thread_reads` | last_read_at, user_id FK, message_id FK, unique index |

## Deferred

- **Group DMs** (2-10 users) — heaviest lift, lowest relative impact. Schema partially supports it (`conversation.type: "group_dm"`). Defer to Phase 29+.
