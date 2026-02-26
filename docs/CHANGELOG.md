### Phase 1: Authentication [DONE]

- [x] `phx.gen.auth` scaffold
- [x] Username field on user accounts
- [x] Avatar URL field on user accounts

### Phase 2: Data Model [DONE]

- [x] Server schema (name, invite code, owner)
- [x] Membership schema (user <-> server join table)
- [x] Channel schema (name, belongs to server)
- [x] Message schema (content, user, channel)
- [x] Chat context module with CRUD operations

### Phase 3: Discord-Dark Theme [DONE]

- [x] Custom Discord color tokens in CSS
- [x] Permanent dark mode (no toggle needed)
- [x] `chat_layout` for the app shell

### Phase 4: Chat UI [DONE]

- [x] Three-panel ChatLive (servers / channels / messages)
- [x] LiveView streams for message list
- [x] PubSub-based real-time message broadcast
- [x] Modals for server/channel creation
- [x] ScrollBottom JS hook for auto-scroll

### Phase 5: Invite System + Presence + Routing [DONE]

- [x] InviteLive for accepting server invites
- [x] Presence module (exists in `presence.ex`)
- [x] Route protection (authenticated routes)
- [x] Leave server functionality

### Phase 6: Message Editing & Deletion [DONE]

- [x] Edit own messages (inline edit UI, `phx-submit` save)
- [x] Delete own messages
- [x] Server owner / admin can delete any message
- [x] "edited" indicator on modified messages
- [x] Confirmation prompt before delete
- [x] Broadcast edits/deletes via PubSub so all clients update in real time

### Phase 7: User Presence Indicators [DONE]

- [x] Track online/offline status via Phoenix Presence
- [x] Online/offline dot indicators on member list
- [x] Member list sidebar in chat view showing presence state with online/offline counts
- [x] Idle detection (done in Phase 21)

### Phase 8: Channel Management [DONE]

- [x] Edit channel name (inline edit, owner/admin only)
- [x] Delete channels (owner/admin only, with confirmation)
- [x] Redirect when current channel is deleted
- [x] Channel reordering (done in Phase 21)

### Phase 9: Roles & Permissions [DONE]

- [x] Role schema (name, color, permission bitfield)
- [x] Default roles: owner, admin, member
- [x] Assign roles to members
- [x] Permission checks on actions (delete messages, manage channels, kick/ban)
- [x] Role-colored usernames in chat and member list

### Phase 10: Server Settings [DONE]

- [x] Server settings modal (name editing, owner only via gear icon)
- [x] Manage members (kick, ban, assign roles — in member list sidebar)
- [x] Ban system (ban schema, banned users blocked from rejoining, unban in settings)
- [x] Transfer ownership (select new owner, old owner becomes member)
- [x] Delete server (owner only, with confirmation)
- [x] Invite link management (view invite code, regenerate)

### Phase 11: File Uploads & Image Attachments [DONE]

- [x] Image upload on messages (store via local uploads)
- [x] Image preview / lightbox in chat
- [x] File attachment support (non-image files with download link)
- [x] Upload size limits and type validation (8 MB max, allowed file types)
- [x] Drag-and-drop upload

### Phase 12: User Profiles & Avatar Uploads [DONE]

- [x] Profile page (username, avatar, about me)
- [x] Avatar image upload (replace URL-only approach)
- [x] User profile popover on click in chat/member list
- [x] Account settings (change email, password, username) — settings gear + logout in user info bar

### Phase 13: Typing Indicators [DONE]

- [x] Broadcast typing events via PubSub
- [x] "User is typing..." indicator below message input
- [x] Debounce/throttle typing events (2s client-side throttle, 3s server-side expiry)
- [x] Multiple users typing display ("A, B, and C are typing...")

### Phase 14: Emoji Reactions [DONE]

- [x] Reaction schema (message, user, emoji) with unique index
- [x] Add/remove reactions on messages (toggle pattern)
- [x] Reaction count display under messages (grouped emoji pills, highlighted for current user)
- [x] Emoji picker component (28 common emojis in popover grid)
- [x] Broadcast reactions via PubSub (reuses existing {:message_updated, msg} pattern)

### Phase 15: Direct Messages [DONE]

- [x] DM conversation schema (between two users) — Conversation, ConversationMember schemas + migration
- [x] DM list in sidebar (separate from servers) — DmLive with conversation list sidebar
- [x] DM chat view reusing existing message components — full chat with attachments, typing indicators
- [x] User search to start new DMs — search by username/email modal
- [x] DM entry point in ChatLive server sidebar — chat bubble icon at top of server list
- [x] Online status in DM list (done in Phase 21)

### Phase 16: Threads & Replies [DONE]

- [x] Reply-to on messages (quote reference) — reply_to_id FK, reply button on hover, quoted context above replies
- [x] Thread view (sidebar or inline expansion) — thread sidebar panel with parent message + all replies
- [x] Reply count badges on messages — clickable to open thread panel
- [x] Reply preview bar above message input when composing a reply
- [x] Real-time thread updates — new replies appear in open thread panel via PubSub

### Phase 17: Search [DONE]

- [x] Full-text search across messages in a server (ILIKE with sanitized input)
- [x] Filter by channel, user
- [x] Search results with context and jump to channel
- [x] Search UI (modal with live filtering, debounced input)

### Phase 18: Notifications [DONE]

- [x] Unread message count badges on channels (white dot for unread, red pill for mentions)
- [x] @mention detection and highlighting (blurple highlight in message text, mention count tracking)
- [x] Channel read tracking (channel_reads table with last_read_at timestamps)
- [x] Real-time unread count updates (mark-as-read on channel visit, increment on new messages)
- [x] Browser notifications (done in Phase 21)

### Phase 19: Mobile Responsiveness [DONE]

- [x] Responsive sidebar (collapsible on small screens)
- [x] Touch-friendly interactions
- [x] Mobile-optimized message input
- [x] Swipe gestures for panel navigation
- [x] Test across common screen sizes

### Phase 20: Voice Chat [DONE]

P2P WebRTC voice chat with LiveView signaling (MVP — mesh topology, STUN only).

- [x] Voice channel type (already existed as placeholder, now interactive)
- [x] WebRTC signaling via LiveView events (push_event / handle_event relay)
- [x] P2P mesh peer connections (up to ~5-6 users/channel)
- [x] Browser Opus codec via WebRTC (getUserMedia with echoCancellation, noiseSuppression, autoGainControl)
- [x] Voice activity detection (AnalyserNode frequency threshold)
- [x] Mute/deafen controls (sidebar voice bar + voice channel view)
- [x] "Who is speaking" indicators (green ring pulse animation in sidebar + main view)
- [x] Per-user volume control (0-200%, persisted to localStorage, GainNode routing)
- [x] Voice presence via Phoenix Presence on `"voice:#{channel_id}"` topics
- [x] Auto-leave on server switch, cleanup on disconnect/tab close
- [x] Voice channel main view (large user circles, join/disconnect buttons)
- [x] SFU integration (ex_webrtc/Livekit) for 10+ users — deferred to Phase 24
- [x] TURN server (coturn) for restrictive networks — deferred to Phase 24
- [x] Push-to-talk with global hotkeys — deferred (requires Phase 23 desktop wrapper)
- [x] Noise suppression (RNNoise via WASM) — deferred to Phase 24
  - Validation: user should be able to eat while talking and eating noise is cancelled out

### Phase 21: Polish & Deferred Features [DONE]

Quick wins and medium-lift deferred items.

- [x] Idle detection (auto-idle after 5 min inactivity, yellow dot, Presence.update)
- [x] Online status in DM list (wire Presence into DmLive)
- [x] Message pinning (pinned_at column + pinned messages panel — new migration)
- [x] Channel reordering (position field exists, context fn + arrow UI)
- [x] Browser notifications (Notification API permission prompt + JS hook)
- [x] Loading skeletons (shimmer CSS animation class)
- [x] Empty states (no servers, no channels — contextual prompts with icons + CTAs)

### Phase 22: Branding & Landing Page [DONE]

Flint brand identity — ember orange (#E8613C), Instrument Serif + DM Sans typography, warm-dark palette.

- [x] Self-hosted fonts (Instrument Serif regular+italic, DM Sans latin+latin-ext woff2)
- [x] CSS theme rename: all `discord-*` tokens → `flint-*` with updated warm-dark values
- [x] daisyUI theme renamed from "discord" to "flint" with ember orange primary/accent
- [x] Logo SVG (Flint spark mark), favicon SVG, apple-touch-icon PNG, site.webmanifest
- [x] Root layout: Flint meta tags, OG tags, favicon links, live_title "Flint", theme-color #1A1614
- [x] Landing page at `/` for unauthenticated users (hero, problem cards, features, CTA)
- [x] PageController renders landing page instead of redirecting to login
- [x] Scroll reveal JS (IntersectionObserver in app.js)
- [x] Login/register/confirm pages: Flint spark logo + wordmark, "Welcome back" / "Create your account"
- [x] Sidebar branding: DM/home button replaced with Flint ember spark mark
- [x] Loading splash screen (CSS-only pulse-glow animation, hidden on LiveView connect)
- [x] OG image (1200x630 PNG generated from SVG)
- [x] Topbar progress bar color updated to ember orange

### Phase 23: Desktop App (Tauri v2 Wrapper) [DONE]

Native desktop experience via Tauri v2 WebView shell pointing at the Phoenix server.

- [x] Tauri v2 project scaffold (`desktop/`) wrapping Phoenix app (WebView → localhost:4000)
- [x] System tray with Flint spark icon (Show/Online/Idle/DND/Launch on Startup/Check for Updates/Quit)
- [x] Close-to-tray behavior (window hides instead of quitting)
- [x] Global push-to-talk hotkey (Cmd+Shift+Space → ptt-press/ptt-release events)
- [x] Native notifications (Notification API monkey-patch routes to OS notifications via desktop bridge)
- [x] Auto-launch on startup (macOS LaunchAgent toggle in tray menu)
- [x] Deep link handling (`flint://invite/CODE` → WebView navigation)
- [x] Auto-update mechanism (tauri-plugin-updater, GitHub Releases endpoint, signing keys)
- [x] Desktop bridge JS (`assets/js/desktop-bridge.js`) — notification relay, PTT relay, badge sync, update handler
- [x] VoiceChat hook PTT interface (`window.__flintVoice` with setMuted/isMuted)
- [x] App icons generated from Flint spark SVG (icns, ico, PNG sizes)

### Phase 24: Voice & Video Upgrades [DONE]

Replaced P2P WebRTC mesh with server-side SFU using ex_webrtc. Room/Peer GenServer tree, RNNoise WASM noise suppression, camera video, screen sharing, simulcast, and per-channel bitrate config.

- [x] SFU integration (ex_webrtc) — dependency added, Peer GenServer started
- [x] TURN server (Rel, Elixir TURN) — IceConfig module with env-based config, time-limited credentials
- [x] Room/RoomSupervisor GenServer tree
- [x] VoiceChat hook rewrite (P2P → SFU)
- [x] Noise suppression (RNNoise via WASM)
- [x] Screen sharing (WebRTC getDisplayMedia)
- [x] Camera video streams
- [x] Video grid layout (CSS Grid)
- [x] Bandwidth-adaptive quality (simulcast)
- [x] Voice quality indicator (RTT/ping display)
- [x] VAD sensitivity slider
- [x] ICE restart & reconnection
- [x] Per-channel bitrate configuration

### Phase 26: Message Enhancements & UX Refresh [DONE]

UX/brand alignment + rich text and content embedding.

**Part A: UX/Brand Alignment**
- [x] Token fixes: `text-white` → `text-flint-text` (~25 replacements), `#dcddde` → `#F5EDE6` fallbacks, `text-brand` → `text-flint-ember`, `hover:bg-[#FF6B3D]` → `hover:brightness-110`
- [x] Typography: `font-display` (Instrument Serif) on all modal headings, welcome messages, brand moments (13 headings)
- [x] Component/theme: Input focus rings → ember orange, daisyUI secondary → warm neutral, accent → flint-green

**Part B: Message Features**
- [x] Markdown formatting (Earmark — bold, italic, strikethrough, code blocks, inline code, XSS-safe)
- [x] Link previews (schema, async OG fetcher, ember-accent preview cards below messages)
- [x] Message history pagination (cursor-based, IntersectionObserver sentinel, scroll-position preservation)
- [x] Custom emoji uploads (per-server, admin upload UI, `:name:` syntax rendering, emoji picker section)
- [x] Message edit history (version table, clickable "(edited)" indicator, inline history popover)

### Phase 27: Infrastructure & Quality [DONE]

Production readiness, bug fixes, and desktop app hardening. Remaining infrastructure items (deployment, S3, caching, tests) redistributed to Phases 30-35.

**Bug Fixes**
- [x] Fix user link branding (already resolved — no remaining blurple references)
- [x] Fix chat box — text not clearing after send (push_event + InsertEmoji hook reset)
- [x] Fix @mentions — now clickable links to user profiles (highlight_mentions/2 with member lookup)
- [x] Fix image upload — normalized path construction to relative paths + mkdir_p

**Desktop App Polish**
- [x] Badge count selector hardened (data-badge-type attribute instead of brittle CSS selector)
- [x] PTT state machine robustness (restore previous mute state on release)
- [x] Notification mock completeness (addEventListener/removeEventListener stubs)
- [x] Offline error boundary (Flint-branded reconnecting overlay with retry)
- [x] Deep link validation (whitelist allowed prefixes, reject path traversal)
- [x] Tray status sync to server (emit event to WebView → LiveView Presence update)
- [x] Splash/loading screen (Flint-branded with ember glow animation)
- [x] Desktop logging (log crate + strategic debug/info statements)
- [x] Sidebar observer improved (MutationObserver instead of polling interval)

### Phase 28: Foundation Polish [DONE]

Bug fixes and UX micro-interactions for a polished baseline.

**Bug Fixes**
- [x] Rename "ChatApp" → "Flint" in welcome text and email sender
- [x] Lighten `flint-muted` token to pass WCAG AA contrast (4.6:1)
- [x] Eliminate double navigation flash on server auto-channel redirect
- [x] Fix DM scroll position preservation (smart ScrollBottom hook)
- [x] Update default role colors to Flint brand palette (owner/admin/member)
- [x] Correct ROADMAP Phase 24 status from DONE to IN PROGRESS

**UX Polish**
- [x] Modal open/close animations (scale + fade via CoreComponents show/hide)
- [x] Message appear/delete animations (fade-up on mount, collapse on remove)
- [x] Message action button opacity transitions (replace show/hide toggle)
- [x] Button loading/disabled states (`phx-disable-with` on submit buttons)
- [x] Autofocus on modal inputs (`JS.focus` chained to show commands)
- [x] Copy invite link button with clipboard hook
- [x] Emoji picker accessible from message input
- [x] Skeleton loading screens for channel transitions (async data loading)
- [x] Custom Flint-styled confirmation modals (replace browser `confirm()`)
- [x] Lazy loading for images (`loading="lazy"` on avatars and attachments)

### Phase 29: Rich Text Editor & @Mentions [DONE]

Replace the plain text message input with a TipTap (ProseMirror) rich text editor featuring markdown shortcuts, inline formatting preview, and a floating @mention user selector with role-colored chips.

**Architecture:** TipTap editor runs inside a `RichEditor` LiveView JS hook. Content serializes to markdown and syncs to a hidden `<input>` for standard `phx-submit`. No schema changes — messages are still stored as markdown strings. The @mention extension provides a floating popup populated from the existing `@members` socket assign. Server-side rendering uses the existing `highlight_mentions/2` function enhanced with role colors.

**Dependencies:** `@tiptap/core`, `@tiptap/pm`, `@tiptap/starter-kit`, `@tiptap/extension-mention`, `@tiptap/extension-placeholder`, `tippy.js` (npm, installed to `assets/`)

**Reference plans:** `docs/plans/2026-02-24-rich-editor-mentions-design.md`, `docs/plans/2026-02-24-rich-editor-mentions-plan.md`

**Setup & Dependencies**
- [x] Initialize npm in `assets/` and install TipTap packages (`@tiptap/core`, `@tiptap/pm`, `@tiptap/starter-kit`, `@tiptap/extension-mention`, `@tiptap/extension-placeholder`, `tippy.js`)
- [x] Verify esbuild resolves new packages (`mix assets.build`)

**Rich Editor Core**
- [x] Create `RichEditor` JS hook (`assets/js/rich-editor.js`) with TipTap + StarterKit + Placeholder
- [x] Markdown serializer (TipTap doc → markdown string for hidden input)
- [x] Enter to submit, Shift+Enter for newline
- [x] Handle `message_sent` (clear editor) and `insert_emoji` (insert at cursor) push events
- [x] Typing indicator dispatch (throttled keydown event)

**Template Integration**
- [x] Replace plain `<input>` with TipTap `div[data-rich-editor]` + hidden input in message form
- [x] Change `phx-hook` from `InsertEmoji` to `RichEditor` on message form
- [x] Pass `data-members` JSON attribute (member list with avatars, role colors, online status)
- [x] Remove old `InsertEmoji` colocated hook (functionality absorbed by RichEditor)
- [x] Verify emoji picker, file uploads, and edit form still work with new editor

**Editor Styles**
- [x] TipTap base styles (`.tiptap` outline, placeholder, paragraph spacing)
- [x] Inline formatting styles (bold, italic, strikethrough, inline code, code blocks, blockquotes, lists) — all Flint-themed
- [x] Mention chip styles in editor (role-colored bg at 20% opacity, role-colored text, pill shape)
- [x] Mention suggestion popup styles (`bg-flint-server`, avatar + username + online dot + role color)

**@Mention System**
- [x] Add `@tiptap/extension-mention` with custom suggestion renderer using tippy.js
- [x] Floating dropdown on `@` trigger (cursor-anchored, max 8 results, client-side username filter)
- [x] Dropdown items: avatar, username (role-colored), online indicator
- [x] Keyboard navigation (arrow keys + Enter) and click selection
- [x] Mention chips: styled pill, role-colored, atomic delete on backspace
- [x] Serialize mentions as `@username` in markdown output

**Role-Colored Mention Rendering**
- [x] Update `highlight_mentions/2` to look up role color per member (replaced hardcoded `#dee0fc`)
- [x] Matched mentions: role-colored bg (20% opacity) + role-colored text + link to `/profile/:id`
- [x] Unmatched mentions: ember orange fallback styling
- [x] Remove legacy Discord-era `#dee0fc` blue mention color

**Dynamic Updates & Polish**
- [x] Handle member list changes in `updated()` lifecycle (re-parse `data-members`)
- [x] Use mutable members ref so mention suggestions always reflect current membership
- [x] DM live view: leave `InsertEmoji` hook untouched (separate scope, future phase)
