# Chat App Roadmap

## Flint App Roadmap

**Last updated:** 2026-02-25

---

## Completed Phases

See [[docs/CHANGELOG.md]] for phase details

### Phase 1 : Authentication [√]

### Phase 2: Data Model [√]

### Phase 3: Discord-Dark Theme [√]

### Phase 4: Chat UI [√]

### Phase 5: Invite System + Presence + Routing [√]

### Phase 6: Message Editing & Deletion [√]

### Phase 7: User Presence Indicators [√]
- [ ] Presence count on server list — deferred to Phase 25A\
### Phase 8: Channel Management [√]
- [ ] Channel categories/groups — deferred to Phase 25B
### Phase 9: Roles & Permissions [√]

### Phase 10: Server Settings [√]

### Phase 11: File Uploads & Image Attachments [√]

### Phase 12: User Profiles & Avatar Uploads [√]

### Phase 13: Typing Indicators [√]

### Phase 14: Emoji Reactions [√]

### Phase 15: Direct Messages [√]

### Phase 16: Threads & Replies [√]

- [ ] Thread notification / unread tracking — deferred to Phase 25
- [ ] "Jump to reply" navigation — deferred to Phase 25

### Phase 17: Search [√]

- [ ] Date range filter — deferred to Phase 25A
- [ ] Highlight matched text in results — deferred to Phase 25A

### Phase 18: Notifications [√]

- [ ] Notification settings per channel (all, mentions, none) — deferred to Phase 25B

### Phase 19: Mobile Responsiveness [√]

### Phase 20: Voice Chat [√]

### Phase 21: Polish & Deferred Features [√]

### Phase 22: Branding & Landing Page [√]

### Phase 23: Desktop App (Tauri v2 Wrapper) [√]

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

### Phase 25A: Quick Wins & Polish

Low-complexity deferred items — search improvements, navigation, and presence indicators.

- [ ] "Jump to reply" navigation (click quoted reply to scroll to original message)
- [ ] Search: date range filter (from/to date pickers)
- [ ] Search: highlight matched text in results
- [ ] Presence count on server list (online member count badge on server icons)

### Phase 25B: Advanced Features

Higher-complexity deferred items — structural changes to channels, notifications, threads, and DMs.

- [ ] Channel categories/groups (visual grouping in sidebar, collapsible, drag to reorder)
- [ ] Notification settings per channel (all / mentions only / none — per-user preference)
- [ ] Thread unread tracking (unread badge on threads, mark thread read on open)
- [ ] Group DMs (2-10 users, group name + avatar, add/remove members)

### Phase 26: Message Enhancements & UX Refresh [√]

### Phase 27: Infrastructure & Quality [IN PROGRESS]

Production readiness, bug fixes, and desktop app hardening.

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

**Remaining**
- [ ] Production deployment config (Docker, Elixir releases, env-based config)
- [ ] Cloud file storage (migrate local uploads to S3-compatible storage)
- [ ] Rate limiting (message sends, API calls, upload frequency)
- [ ] Full-text search upgrade (PostgreSQL tsvector/tsquery, replace ILIKE)
- [ ] Comprehensive test suite (LiveView integration tests for key user flows)
- [ ] Accessibility pass (ARIA labels, keyboard navigation, focus management, screen reader support)
- [ ] Write some tests to validate that voice data is getting through when a user tests it
- [ ] Active "talking" indicator

### Phase 28: Foundation Polish [√]

### Phase 29: Rich Text Editor & @Mentions [√]

---

### Creative

### Brand Collateral Reference

Existing brand assets in `assets/brand/`:
- `flint-brand-identity-v2.html` — full visual identity spec (logo mark, color system, type samples)
- `flint-brand-analysis-and-gtm.md` — brand narrative, positioning matrix, competitor analysis
- `flint-campaign-playbook.md` — marketing campaign guidelines
- `flint-conquest-playbook.md` — competitive strategy
- `flint-discord-conquest.html` — competitive positioning visual
- `flint-landing.html` — landing page reference implementation

---

## Backlog (Non-phase)

- [x] Restore settings/logout navigation (added gear + logout icons in user info bar)
- [x] Rename all instances of "ChatApp" or mentions of chat app to new branding (user-facing text done; Elixir module names remain as `ChatApp` — structural)
- [ ] Animated loading screen (campfire/burning ember animation instead of CSS pulse)
- [ ] Reusable brand components and design system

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
