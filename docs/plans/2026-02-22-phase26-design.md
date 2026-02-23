# Phase 26: Message Enhancements & UX Refresh — Design

**Goal:** Bring the app into full compliance with Flint's Design Best Practices, then add rich message features (markdown, link previews, pagination, custom emoji, edit history).

**Architecture:** UX fixes first (mechanical token replacements + component updates), then message features built on server-side rendering (Earmark for markdown, async GenServer for OG metadata fetching).

---

## Part A: UX/Brand Alignment

### A1. Token Fixes (mechanical find-replace)

| Find | Replace | Files | Count |
|------|---------|-------|-------|
| `text-white` | `text-flint-text` | chat_live, dm_live, invite_live, user_profile_live | ~25 |
| `#dcddde` (hardcoded fallback) | `#F5EDE6` | chat_live.html.heex (role colors) | 2 |
| `text-brand` | `text-flint-ember` | user_session_html/new, user_registration_html/new | 2 |
| `hover:bg-[#FF6B3D]` | `hover:brightness-110` | page_html/home.html.heex | 2 |

### A2. Typography Fixes

Add `font-display` class to all modal headings and brand moments:
- Create Server modal title
- Create Channel modal title
- Server Settings modal title
- Search modal title
- New DM modal title
- Welcome message in empty channels
- Invite page headers
- Profile page header

### A3. Component-Level Fixes

**`core_components.ex` `<.input>`:**
- Add `focus:ring-flint-ember focus:border-flint-ember` to input class
- Add `placeholder-flint-muted` to input class

**daisyUI theme tokens in `app.css`:**
- `--color-primary`: keep as ember orange (`oklch(60% 0.19 30)`)
- `--color-secondary`: change to warm neutral (`oklch(45% 0.02 50)`) — for secondary buttons
- `--color-accent`: change to flint-green (`oklch(65% 0.15 160)`) — for success/online states

**Modal restyling:**
- Consistent `p-6` padding on all modal content areas
- `font-display` on all modal `<h2>` headings
- `text-flint-text` on all modal body text
- No structural changes (keep existing custom div pattern)

### A4. Desktop-Specific Fixes

- Verify message input clears on send in Tauri WebView
- Verify self-hosted fonts load correctly in Tauri WebView context

---

## Part B: Message Features

### B5. Markdown Formatting

**Dependency:** `earmark` (Elixir markdown library)

**Module:** `Chat.Markdown`
- Converts markdown to safe HTML
- Allowed tags: `<strong>`, `<em>`, `<del>`, `<code>`, `<pre>`
- Strips all other HTML tags (XSS prevention)
- Applied at render time in templates (not stored as HTML)

**Supported syntax:**
- `**bold**` → **bold**
- `*italic*` → *italic*
- `~~strikethrough~~` → ~~strikethrough~~
- `` `inline code` `` → `inline code`
- Triple-backtick code blocks with language hint

**Styling:**
- Code blocks: `bg-flint-server` background, monospace font, `rounded` border, `p-3` padding
- Inline code: `bg-flint-input` background, `px-1 py-0.5 rounded-sm` padding

### B6. Link Previews / URL Embeds

**Schema:** `link_previews` table
- `id`, `message_id` (FK), `url`, `title`, `description`, `image_url`, `fetched_at`
- Unique index on `(message_id, url)`

**Module:** `Chat.LinkPreview`
- Detect URLs in message content on create
- Spawn async Task to fetch OG metadata (using `Req` HTTP client)
- Parse `og:title`, `og:description`, `og:image` from HTML `<meta>` tags
- Rate limit: max 3 previews per message
- Cache: skip re-fetching URLs seen in last 24h
- Timeout: 5s per fetch, fail gracefully

**Rendering:**
- Preview card below message: image (if present) + title + description + domain name
- Styled as `bg-flint-channel` card with `rounded-lg` border, `border-l-4 border-flint-ember`
- Clickable — opens URL in new tab

**Real-time:**
- When async fetch completes, broadcast `{:link_preview_ready, message_id}` via PubSub
- LiveView handles event by re-rendering the message with its preview

### B7. Message History Pagination

**Current:** All messages loaded at once per channel.
**New:** Load 50 messages initially, paginate on scroll-up.

**Changes:**
- `Chat.list_messages/2` gains `before_id` and `limit` params
- LiveView stream uses cursor-based pagination (message ID as cursor)
- "Load older messages" trigger: IntersectionObserver on a sentinel element at top of message list
- When triggered: `handle_event("load-more", ...)` fetches next 50, prepends to stream
- Scroll position preserved after prepend (JS hook)

### B8. Custom Emoji Uploads

**Schema:** `custom_emojis` table
- `id`, `server_id` (FK), `name` (unique per server), `image_path`, `uploaded_by` (FK to users)
- Validation: name alphanumeric + underscores, image max 256KB, PNG/GIF only

**Upload UI:**
- New section in server settings (admin/owner only)
- Upload form: name input + file input
- List existing custom emojis with delete button

**Usage in messages:**
- Detect `:emoji_name:` pattern in message content
- Replace with `<img>` tag pointing to the emoji image
- Applied at render time alongside markdown

**Emoji picker:**
- Add "Server" tab to emoji picker showing custom emojis for current server

### B9. Message Edit History

**Schema:** `message_versions` table
- `id`, `message_id` (FK), `content`, `edited_at`

**Behavior:**
- On message edit, save previous content to `message_versions` before updating
- Messages with versions show "(edited)" indicator (already exists) — now clickable
- Click "(edited)" → popover showing previous versions with timestamps
- Most recent version at top, original at bottom

---

## Execution Order

1. **A1-A4:** UX/brand alignment (can be done as one batch)
2. **B5:** Markdown formatting (foundation for message rendering)
3. **B6:** Link previews (depends on message rendering pipeline)
4. **B7:** Message pagination (independent)
5. **B8:** Custom emoji (depends on markdown rendering for `:emoji:` syntax)
6. **B9:** Message edit history (independent)

Steps B7 and B9 can be parallelized after B5 is done.
