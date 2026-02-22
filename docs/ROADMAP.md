# Chat App Roadmap

## Discord Clone - Phoenix 1.8 / LiveView

**Last updated:** 2026-02-22

---

## Completed Phases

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
- [ ] Presence count on server list — deferred to Phase 25

### Phase 8: Channel Management [DONE]

- [x] Edit channel name (inline edit, owner/admin only)
- [x] Delete channels (owner/admin only, with confirmation)
- [x] Redirect when current channel is deleted
- [x] Channel reordering (done in Phase 21)
- [ ] Channel categories/groups — deferred to Phase 25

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
- [ ] Group DMs (2-10 users) — deferred to Phase 25

### Phase 16: Threads & Replies [DONE]

- [x] Reply-to on messages (quote reference) — reply_to_id FK, reply button on hover, quoted context above replies
- [x] Thread view (sidebar or inline expansion) — thread sidebar panel with parent message + all replies
- [x] Reply count badges on messages — clickable to open thread panel
- [x] Reply preview bar above message input when composing a reply
- [x] Real-time thread updates — new replies appear in open thread panel via PubSub
- [ ] Thread notification / unread tracking — deferred to Phase 25
- [ ] "Jump to reply" navigation — deferred to Phase 25

### Phase 17: Search [DONE]

- [x] Full-text search across messages in a server (ILIKE with sanitized input)
- [x] Filter by channel, user
- [x] Search results with context and jump to channel
- [x] Search UI (modal with live filtering, debounced input)
- [ ] Date range filter — deferred to Phase 25
- [ ] Highlight matched text in results — deferred to Phase 25

### Phase 18: Notifications [DONE]

- [x] Unread message count badges on channels (white dot for unread, red pill for mentions)
- [x] @mention detection and highlighting (blurple highlight in message text, mention count tracking)
- [x] Channel read tracking (channel_reads table with last_read_at timestamps)
- [x] Real-time unread count updates (mark-as-read on channel visit, increment on new messages)
- [x] Browser notifications (done in Phase 21)
- [ ] Notification settings per channel (all, mentions, none) — deferred to Phase 25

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
- [ ] SFU integration (ex_webrtc/Livekit) for 10+ users — deferred to Phase 24
- [ ] TURN server (coturn) for restrictive networks — deferred to Phase 24
- [ ] Push-to-talk with global hotkeys — deferred (requires Phase 23 desktop wrapper)
- [ ] Noise suppression (RNNoise via WASM) — deferred to Phase 24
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

Replaced P2P WebRTC mesh with server-side SFU using ex_webrtc. Up to 25 participants per voice channel (Discord parity).

- [x] SFU integration (ex_webrtc) — Room/Peer/RoomSupervisor GenServer tree, single PeerConnection per client
- [x] TURN server (Rel, Elixir TURN) — IceConfig module with env-based config, time-limited credentials
- [x] Noise suppression (RNNoise via WASM) — AudioWorklet processor, toggle UI, lazy-loaded
  - Validation: user can eat while talking and eating noise is suppressed
- [x] Screen sharing (WebRTC getDisplayMedia) — voice channels only, presenter view layout
- [x] Camera video streams in voice channels — getUserMedia video, per-user video tiles
- [x] Video grid layout (CSS Grid) — 2x2→3x3→speaker+grid adaptive, presenter mode for screen share
- [x] Bandwidth-adaptive quality (simulcast) — 3-layer (h/m/l), server-side layer selection via Munger
- [x] Voice quality indicator (RTT/ping display) — color-coded latency in voice bar
- [x] VAD sensitivity slider — configurable threshold, persisted to localStorage
- [x] ICE restart & reconnection — exponential backoff (5 attempts), reconnecting indicator
- [x] Per-channel bitrate configuration — 32-384 kbps, server owner setting

### Phase 25: Advanced Features & Remaining Deferrals

Collected deferred items from earlier phases plus new functionality.

- [ ] Channel categories/groups (visual grouping in sidebar, collapsible, drag to reorder)
- [ ] Notification settings per channel (all / mentions only / none — per-user preference)
- [ ] Thread unread tracking (unread badge on threads, mark thread read on open)
- [ ] "Jump to reply" navigation (click quoted reply to scroll to original message)
- [ ] Group DMs (2-10 users, group name + avatar, add/remove members)
- [ ] Search: date range filter (from/to date pickers)
- [ ] Search: highlight matched text in results
- [ ] Presence count on server list (online member count badge on server icons)

### Phase 26: Message Enhancements

Rich text and content embedding.

- [ ] Markdown formatting (bold, italic, strikethrough, code blocks, inline code)
- [ ] Link previews / URL embeds (OpenGraph metadata unfurling)
- [ ] Message history pagination (infinite scroll, load older messages on scroll-up)
- [ ] Custom emoji uploads (per-server emoji, emoji management UI for admins)
- [ ] Message edit history (view previous versions of edited messages)

### Phase 27: Infrastructure & Quality

Production readiness and long-term maintainability.

- [ ] Production deployment config (Docker, Elixir releases, env-based config)
- [ ] Cloud file storage (migrate local uploads to S3-compatible storage)
- [ ] Rate limiting (message sends, API calls, upload frequency)
- [ ] Full-text search upgrade (PostgreSQL tsvector/tsquery, replace ILIKE)
- [ ] Comprehensive test suite (LiveView integration tests for key user flows)
- [ ] Accessibility pass (ARIA labels, keyboard navigation, focus management, screen reader support)

---

## Backlog (Non-phase)

- [x] Restore settings/logout navigation (added gear + logout icons in user info bar)
- [ ] Rename all instances of "ChatApp" or mentions of chat app to new branding
- [ ] Animated loading screen (campfire/burning ember animation instead of CSS pulse)

---

## Future Ideas (Unprioritized)

- Server discovery / public server listing
- Bot / integration framework (webhooks, slash commands)
- Audit log for admin actions
- Spatial / 3D audio for voice channels
- End-to-end encryption (Signal protocol or similar)
- Soundboard (per-server sound clips in voice channels)
- Scheduled / slow-mode channels
- Server templates (pre-configured channel layouts)
- User status messages (custom status text + emoji)
- Message bookmarks / saved messages
