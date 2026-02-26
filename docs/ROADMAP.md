# Chat App Roadmap

## Flint App Roadmap

**Last updated:** 2026-02-25

---

## Competitive Readiness (vs. Discord)

Based on [COMPETITIVE_ANALYSIS.md](COMPETITIVE_ANALYSIS.md) — 6-agent research team audit.

| Domain | Score | Status |
|--------|-------|--------|
| Core Messaging UX | **6/10** | Functional but unpolished |
| Voice/Video | **8/10** | Genuinely competitive SFU stack |
| Trust & Safety | **1/10** | Not ready for public communities |
| Monetization & Growth | **1/10** | Zero functioning revenue streams |
| Developer Platform | **0.5/10** | Zero external developer surface area |
| Community Engagement | **3/10** | Missing engagement layer and self-expression |

**Feature parity: ~76 features implemented, ~131 missing (37% parity)**

### Key Strengths
- Voice/Video SFU (ex_webrtc, simulcast, RNNoise, screen share) — production-grade
- Real-time architecture (Phoenix PubSub + LiveView streams) — elegant and performant
- Clean data model (Ecto.Multi atomicity, bitfield permissions)
- Distinctive brand identity (ember orange, warm-dark palette)
- Creator payments foundation (Stripe Connect, 90/10 split)
- Desktop app (Tauri v2, system tray, PTT, native notifications, auto-update)

### Critical Gaps
1. **Developer Ecosystem** — 0 external developer surface area (Discord: 680K+ devs, 500K+ bots)
2. **Trust & Safety** — Basic ban/kick only (Discord: AutoMod, ML detection, CSAM scanning, reporting)
3. **Engagement & Monetization** — No revenue flywheel (Discord: Nitro, boosting, cosmetics, GIFs, activities)

---

## Completed Phases

See [[docs/CHANGELOG.md]] for phase details

### Phase 1 : Authentication [DONE]

### Phase 2: Data Model [DONE]

### Phase 3: Discord-Dark Theme [DONE]

### Phase 4: Chat UI [DONE]

### Phase 5: Invite System + Presence + Routing [DONE]

### Phase 6: Message Editing & Deletion [DONE]

### Phase 7: User Presence Indicators [DONE]

### Phase 8: Channel Management [DONE]

### Phase 9: Roles & Permissions [DONE]

### Phase 10: Server Settings [DONE]

### Phase 11: File Uploads & Image Attachments [DONE]

### Phase 12: User Profiles & Avatar Uploads [DONE]

### Phase 13: Typing Indicators [DONE]

### Phase 14: Emoji Reactions [DONE]

### Phase 15: Direct Messages [DONE]

### Phase 16: Threads & Replies [DONE]

### Phase 17: Search [DONE]

### Phase 18: Notifications [DONE]

### Phase 19: Mobile Responsiveness [DONE]

### Phase 20: Voice Chat [DONE]

### Phase 21: Polish & Deferred Features [DONE]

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

**Remaining** → items redistributed to Phases 30-34 below

### Phase 28: Foundation Polish [DONE]

### Phase 29: Rich Text Editor & @Mentions [DONE]

---

## Current & Future Phases

Priority order driven by [COMPETITIVE_ANALYSIS.md](COMPETITIVE_ANALYSIS.md) — safety first, then UX parity, revenue, engagement, and finally developer ecosystem.

### Phase 30: Safety & Moderation (Pre-Launch Blockers)

**Goal:** Minimum viable trust & safety for public communities. No public launch without these.

Competitive analysis score: Trust & Safety **1/10** → target **5/10**

| # | Feature | Notes |
|---|---------|-------|
| 1 | **Message rate limiting** | Hammer or custom plug; per-user + per-channel limits. Currently zero rate limiting — trivial DoS vector |
| 2 | **AutoMod keyword/regex filtering** | Server-configurable word filters, regex rules, mention spam detection |
| 3 | **User reporting system** | Report messages/users to server moderators; legally required for UGC platforms |
| 4 | **User timeout/mute** | 60s-28d temporary silence; currently only kick or permanent ban |
| 5 | **Audit logging** | Full mod action log (bans, kicks, deletes, role changes, settings) |
| 6 | **Blocked users** | Block hides messages and prevents DMs; no self-serve harassment protection today |
| 7 | **DM consent / message requests** | Consent gate before strangers can DM; currently any user can DM anyone |
| 8 | **Two-factor authentication (2FA)** | TOTP; compromised mod accounts currently have no second factor |
| 9 | **NSFW channel gating** | Per-channel NSFW flag + age verification prompt |
| 10 | **Content scanning (uploads)** | Malware scanning at minimum; CSAM detection for legal compliance |
| 11 | **Bulk message purge** | Mass delete (e.g. last N messages, by user); currently single-message only |
| 12 | **Anti-raid mode** | Auto-pause joins during suspicious join velocity |
| 13 | **Mention spam detection** | Limit @mentions per message; currently unlimited |

### Phase 31: Core UX Parity

**Goal:** Close the UX gap Discord users would immediately notice.

Competitive analysis score: Core Messaging UX **6/10** → target **8/10**

| # | Feature | Notes |
|---|---------|-------|
| 1 | **Keyboard shortcuts system** | Ctrl+K quick switcher, Esc mark read, Up arrow edit last, global nav shortcuts |
| 2 | **Accessibility pass** | ARIA labels, focus trapping, skip links, keyboard nav, screen reader support (deferred from Phase 27) |
| 3 | **Channel categories** | Collapsible groups in sidebar, drag to reorder (deferred from Phase 25B) |
| 4 | **Per-channel notification controls** | All / mentions only / none — per-user preference (deferred from Phase 25B) |
| 5 | **Per-channel permission overrides** | Private channels, restricted channels; currently server-wide only |
| 6 | **Syntax highlighting in code blocks** | Language-specific highlighting (e.g. highlight.js) |
| 7 | **Context menus (right-click)** | Message actions, channel actions; currently hover icons only |
| 8 | **Mark channel/server as read** | Bulk clear unreads without visiting each channel |
| 9 | **Spoiler tags** | `\|\|text\|\|` support in markdown renderer |
| 10 | **Message timestamp grouping** | Relative times, collapsed sequential messages from same author |
| 11 | **Slow mode** | Per-channel message cooldown (e.g. 5s, 10s, 30s, 1m, 5m) |
| 12 | **"Jump to reply" navigation** | Click quoted reply to scroll to original message (deferred from Phase 25A) |
| 13 | **Search: date range filter** | From/to date pickers (deferred from Phase 25A) |
| 14 | **Search: highlight matched text** | Highlight matches in results (deferred from Phase 25A) |
| 15 | **Full-text search upgrade** | PostgreSQL tsvector/tsquery, `has:file` operators (deferred from Phase 27) |
| 16 | **Presence count on server list** | Online member count badge on server icons (deferred from Phase 25A) |
| 17 | **Active "talking" indicator** | Visual indicator for who's speaking in voice (deferred from Phase 27) |
| 18 | **Thread unread tracking** | Unread badge on threads, mark thread read on open (deferred from Phase 25B) |

### Phase 32: Revenue & Growth

**Goal:** Establish functioning revenue streams and organic growth mechanics.

Competitive analysis score: Monetization & Growth **1/10** → target **5/10**

| # | Feature | Notes |
|---|---------|-------|
| 1 | **Production deployment config** | Docker, Elixir releases, env-based config (deferred from Phase 27) |
| 2 | **Cloud file storage (S3)** | Migrate local uploads to S3-compatible storage (deferred from Phase 27) |
| 3 | **Production email delivery** | Configure Swoosh adapter for production; currently non-functional |
| 4 | **Complete Stripe checkout flow** | Products, Prices, Checkout Sessions, Customers; foundation exists but no consumer path |
| 5 | **Platform subscription tiers (Flint Pro)** | Free + paid tier; Discord's primary revenue is Nitro |
| 6 | **Feature gating (premium)** | Upload limits, animated avatars, HD streaming behind subscription |
| 7 | **Web Push notifications** | Service worker + VAPID; users unreachable when browser closes |
| 8 | **Email notification digests** | Re-engage lapsed users; no outbound email today |
| 9 | **Server discovery directory** | Public server listing with categories and search; only invite-based growth today |
| 10 | **User onboarding flow** | Welcome screens, guided setup; users currently land on empty `/chat` |
| 11 | **Invite tracking & analytics** | Measure invite source conversion rates |
| 12 | **Server insights dashboard** | Community health metrics (active users, messages, retention) |
| 13 | **Durable job queue** | Oban or similar; currently only `Task.Supervisor` with no retries (deferred from Phase 27) |
| 14 | **Database read replicas / caching** | Horizontal scalability; currently single PG instance, pool size 10 |

### Phase 33: Engagement Layer

**Goal:** Transform Flint from a chat tool into a community hangout.

Competitive analysis score: Community Engagement **3/10** → target **6/10**

| # | Feature | Notes |
|---|---------|-------|
| 1 | **GIF picker (Tenor/GIPHY)** | Inline GIF search; one of Discord's most-used features |
| 2 | **Polls** | Native polls; high engagement even from lurkers |
| 3 | **Custom status (text + emoji)** | Currently only presence states (online/idle/DnD) |
| 4 | **Display names / server nicknames** | Per-server nicknames; currently single username only |
| 5 | **Group DMs** | 2-10 users; schema supports it but unimplemented (deferred from Phase 25B) |
| 6 | **Welcome screen / server guide** | Curated first impression for new members |
| 7 | **Rules screening / membership gating** | Require rules acceptance before accessing server |
| 8 | **Forum channels** | Structured async discussion format |
| 9 | **Scheduled events with RSVP** | Event scheduling, reminders, attendee list |
| 10 | **Stage channels** | Broadcast audio with speaker/audience model |
| 11 | **Stickers** | Sticker system; monetization + expression lever |
| 12 | **Soundboard** | Audio clips in voice channels; per-server sound culture |
| 13 | **Server banner / description** | Rich server branding; currently only name + icon |
| 14 | **Profile badges** | Visual identity markers (subscriber, early supporter, etc.) |
| 15 | **Avatar decorations & profile effects** | Cosmetic shop; monetization vector |
| 16 | **Connected accounts (Spotify, GitHub)** | External service integration on profiles |
| 17 | **Announcement channels** | Cross-server message following |
| 18 | **Referral system** | Referral codes, credits, gifting |

### Phase 34: Developer Platform

**Goal:** Build an external developer ecosystem — the deepest competitive moat.

Competitive analysis score: Developer Platform **0.5/10** → target **4/10**

| # | Feature | Notes |
|---|---------|-------|
| 1 | **REST API v1** | Servers, channels, messages, members, roles; `pipeline :api` exists but is unused |
| 2 | **API token authentication** | Bearer tokens for external services |
| 3 | **API rate limiting with headers** | Per-route + per-token limits with standard rate limit headers |
| 4 | **Bot accounts and tokens** | Dedicated bot user type; no bot concept in User schema today |
| 5 | **OAuth2 provider** | Authorization code + client credentials flows |
| 6 | **Outgoing webhooks** | Channel + event-based webhooks; only inbound Stripe webhook exists |
| 7 | **WebSocket Gateway** | Real-time event stream for external consumers; PubSub is internal-only |
| 8 | **Slash commands + interactions API** | Command registration, callback framework, interactive components |
| 9 | **Message components** | Buttons, select menus, modals in messages |
| 10 | **Developer portal** | Application management interface |
| 11 | **Developer documentation / OpenAPI** | Specs, guides, reference docs |
| 12 | **App directory / marketplace** | Discovery for third-party apps |
| 13 | **SDK / client libraries** | Published API contract, language-specific libraries |
| 14 | **Gateway intents system** | Event subscription control for bots |
| 15 | **Rich Presence / Activity SDK** | Game/activity status system |

### Phase 35: Advanced Safety & Enterprise

**Goal:** Enterprise-grade safety and compliance for large communities.

| # | Feature | Notes |
|---|---------|-------|
| 1 | **Server verification levels** | Account-age and phone-verification gates |
| 2 | **IP banning / fingerprinting** | Bans are user_id only today; trivial evasion |
| 3 | **Phone verification** | Tie accounts to real identities |
| 4 | **AI-based content moderation** | ML content scanning |
| 5 | **Appeals process** | Banned users currently have no recourse |
| 6 | **COPPA / age verification** | Legal compliance for minors; potential COPPA/KOSA violations today |
| 7 | **DMCA takedown process** | Copyright complaint handling |
| 8 | **Transparency reports** | Published safety metrics |
| 9 | **Server templates** | Pre-configured channel layouts for new servers |
| 10 | **Vanity invite URLs** | `flint.chat/yourbrand` instead of random codes |
| 11 | **Server boosting / tier system** | Community investment mechanic |
| 12 | **Comprehensive test suite** | LiveView integration tests for key user flows (deferred from Phase 27) |
| 13 | **Voice tests** | Validate voice data flow end-to-end (deferred from Phase 27) |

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
- [ ] Theme toggle (dark/light/system preference)
- [ ] Embedded activities (Watch Together, games — Discord Activities equivalent)
- [ ] Animated emoji (premium gate)
- [ ] A/B testing / experimentation framework
- [ ] Spatial / 3D audio for voice channels
- [ ] End-to-end encryption (Signal protocol or similar)
- [ ] Message bookmarks / saved messages
