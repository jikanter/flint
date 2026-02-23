# Flint UX Overhaul — Strategic Design Document

**Date:** 2026-02-23
**Scope:** Comprehensive UX improvement strategy to displace Discord
**Methodology:** Six parallel expert evaluations (UX Strategist, UX Engineer, Conversion Strategist, Streaming Engineer, Marketing Strategist, Creator Evangelist) audited the full codebase, producing ~120 recommendations synthesized below.

---

## Executive Summary

Flint has a strong technical foundation (Phoenix LiveView, SFU voice architecture, Tauri desktop) and a genuinely distinctive brand identity (warm-dark palette, Instrument Serif, ember orange). However, six critical gaps prevent it from displacing Discord:

1. **The monetization promise is vaporware** — the landing page's core value proposition ("paid channels, subscriptions, tips") has zero implementation
2. **The viral loop is broken** — invite links require authentication, stripping all context for new users
3. **Accessibility is absent** — zero ARIA attributes, no keyboard shortcuts, no focus management
4. **No onboarding exists** — new users land in a void with the wrong brand name ("Welcome to ChatApp")
5. **Voice/Video Phase 24 is incomplete** — SFU backend ~15% done, no video/screen share/RNNoise
6. **Creator tooling is insufficient** — no custom roles UI, no per-channel permissions, no analytics

The strategy below organizes improvements into 9 phases, sequenced by dependency and impact.

---

## Critical Bugs & Brand Errors (Fix Immediately)

These are not phases — they are defects that should be fixed before any phase work begins.

| # | Issue | Location | Effort |
|---|-------|----------|--------|
| B1 | "Welcome to ChatApp" instead of "Welcome to Flint" | `chat_live.html.heex:1256` | 5 min |
| B2 | Email sender is "ChatApp" at `contact@example.com` | `user_notifier.ex:12` | 5 min |
| B3 | `IdleDetect` hook memory leak — event listeners never removed in `destroyed()` | `chat_live.html.heex:2290-2337` | 15 min |
| B4 | ROADMAP marks Phase 24 as [DONE] but SFU is ~15% implemented | `docs/ROADMAP.md` | 5 min |
| B5 | `flint-muted` color (#8A7E76) fails WCAG AA contrast (~3.5:1 vs 4.5:1 required) | `app.css` color tokens | 15 min |
| B6 | Double navigation flash on server load (push_navigate in load_server_auto_channel) | `chat_live.ex:244` | 30 min |
| B7 | DM ScrollBottom always scrolls to bottom even when loading history (inconsistent with chat) | `dm_live.html.heex:428` | 15 min |
| B8 | Username purple in main app

---

## Phase 28: Foundation Polish (Quick Wins)

**Theme:** High-impact, low-effort fixes that collectively transform perceived quality.
**Estimated effort:** 1-2 weeks
**Dependencies:** None

### 28.1 Modal Animations
- Replace raw `JS.show/JS.hide` with `CoreComponents.show/1` and `hide/1` (which already define 300ms opacity+scale transitions)
- Add `opacity-0` default class on modal backdrops
- Mobile bottom-sheet modals: `translate-y-full` to `translate-y-0` transition
- **Scope:** All 8+ modals (create server, create channel, server settings, search, pins, emoji picker, user popover, new DM)

### 28.2 Message Appear/Delete Animations
- New messages: `phx-mounted` with 150ms fade-up (`opacity-0 translate-y-2` → `opacity-100 translate-y-0`)
- Deleted messages: `phx-remove` with 150ms fade-out + collapse
- Edit mode: crossfade between content and input

### 28.3 Message Action Button Transitions
- Replace `hidden group-hover:flex` with `opacity-0 group-hover:opacity-100 transition-opacity duration-100`
- Add `pointer-events-none group-hover:pointer-events-auto`
- Keep `group-focus-within:opacity-100` for keyboard accessibility

### 28.4 Button Loading/Disabled States
- Add `phx-disable-with="Creating..."` to all form submit buttons
- Use existing `phx-click-loading:opacity-50` CSS variants (defined in app.css but unused)
- Prevent double-submission on all destructive actions

### 28.5 Autofocus on Modal Inputs
- Add `phx-mounted={JS.focus()}` to first input in every modal form
- Scope: create-server, create-channel, new-dm, search modals

### 28.6 Copy Invite Link Button
- Clipboard API copy button next to invite code display
- Brief "Copied!" confirmation toast
- Full URL format: `https://domain/invite/CODE`
- Make invite code visible to all members (not just admins)

### 28.7 Emoji Picker in Message Input
- Add smiley face icon button next to paperclip in message input bar
- Opens existing emoji picker for insertion into message text (not reaction)
- Insert at cursor position via JS hook

### 28.8 Loading/Transition States
- Use existing `.skeleton` CSS class for channel switch placeholders
- Async data loading pattern: render skeletons in `handle_params`, load data via `send(self(), :load_data)`
- Message list skeleton (5-7 shimmer rows mimicking message shape)

### 28.9 Custom Confirmation Modals
- Replace all 10 `data-confirm` browser dialogs with Flint-styled `<.confirm_modal>`
- Warm-dark background, ember confirm button, red for destructive actions
- Instrument Serif heading, proper animation

### 28.10 Lazy Loading for Images
- Add `loading="lazy"` to all message attachment images and avatar images
- Exclude images in initial viewport (first ~5 messages)

---

## Phase 29: Accessibility & Keyboard Power

**Theme:** WCAG AA compliance and keyboard-driven efficiency for power users.
**Estimated effort:** 2-3 weeks
**Dependencies:** Phase 28 (modal animations needed for focus trap UX)

### 29.1 Keyboard Shortcuts System
- Global `KeyboardShortcuts` hook listening for keydown events
- Core shortcuts:
  - `Escape` — close topmost modal/popover/panel
  - `Ctrl/Cmd+K` — open search/quick switcher
  - `Up Arrow` (in empty input) — edit last message
  - `Ctrl/Cmd+Shift+M` — toggle mute
  - `Ctrl/Cmd+E` — emoji picker
  - `?` — show shortcuts help modal
- `phx-window-keydown="handle_key"` on main container

### 29.2 ARIA Landmark Roles
- `role="navigation" aria-label="Server list"` on 72px sidebar
- `role="navigation" aria-label="Channel list"` on 240px sidebar
- `role="main" aria-label="Messages"` on chat area
- `role="complementary" aria-label="Members"` on member list
- `role="dialog" aria-modal="true"` on all modals

### 29.3 ARIA Labels on Icon-Only Buttons
- Add `aria-label` mirroring existing `title` attributes on all icon buttons
- Add `aria-hidden="true"` to decorative `<.icon>` elements
- Scope: settings cog, search, pin, edit, delete, close, mute, deafen, etc.

### 29.4 Focus Trap for Modals
- `FocusTrap` hook: query focusable elements, cycle Tab/Shift+Tab within modal
- Move initial focus to first input or close button on open
- Restore focus to trigger element on close

### 29.5 Touch Target Compliance
- Channel management buttons: increase from `p-0.5 size-3` (~16px) to `p-2 size-4` with `min-w-[44px] min-h-[44px]` on mobile
- Member management controls: same treatment
- Message action buttons: already `p-2` on mobile, verify 44px minimum

### 29.6 Reduced Motion Support
- Wrap custom keyframe animations in `@media (prefers-reduced-motion: no-preference)`
- Use `motion-safe:` / `motion-reduce:` Tailwind variants for transitions
- Static alternatives for `voice-speaking-pulse`, `shimmer`, `breathe`, `fadeUp`

### 29.7 Focus Visible States
- Custom focus ring styles for dark background: `focus-visible:ring-2 focus-visible:ring-flint-ember focus-visible:ring-offset-2 focus-visible:ring-offset-flint-chat`
- Remove `!ring-0` overrides on chat input (replace with proper component variant)

### 29.8 Screen Reader Live Regions
- `aria-live="polite"` on message stream container
- `role="status"` on typing indicator
- `aria-live="assertive"` on voice connection state changes
- `sr-only` labels for online/offline status dots, unread badges

---

## Phase 30: Message Experience

**Theme:** Transform the chat experience from functional to world-class.
**Estimated effort:** 2-3 weeks
**Dependencies:** Phase 28 (animations), Phase 29 (keyboard shortcuts for edit)

### 30.1 Message Coalescing / Grouping
- When consecutive messages are from the same user within 5 minutes:
  - Suppress avatar and username
  - Show only timestamp on hover
  - Reduce vertical padding to `py-0.5`
- Track previous message author/timestamp within stream rendering
- First message in group: full layout. Continuation: compact layout.

### 30.2 Optimistic Message Rendering
- In `handle_event("send_message")`, immediately `stream_insert` a temporary message with `pending: true` flag
- Visual treatment: slightly dimmed opacity (0.7) for pending messages
- Replace with server-confirmed message when PubSub broadcast arrives
- Error state with retry button on timeout

### 30.3 Right-Click Context Menus
- Reusable `<.context_menu>` component with positioning logic
- Message context: Reply, React, Edit (own), Delete (own/mod), Pin, Copy Text, Copy Link
- Channel context: Edit, Delete, Mark as Read
- User context: View Profile, Send DM, Kick, Ban (permission-gated)
- Long-press equivalent on mobile (300ms hold)

### 30.4 Mobile Message Action Sheets
- On mobile, long-press a message → bottom action sheet with all available actions
- Replaces the hover-to-reveal pattern that doesn't work on touch
- Haptic feedback on long-press trigger (where supported)

### 30.5 Draft Message Persistence
- `DraftPersist` hook on message input
- Save draft per channel to `localStorage` on keyup (debounced 500ms)
- Restore draft on channel switch mount
- Clear on successful send

### 30.6 Markdown Formatting Toolbar
- Small toolbar above message input: Bold, Italic, Strikethrough, Code, Link
- Buttons wrap selected text in markdown syntax
- "Markdown supported" help link → cheat sheet popover
- Preview toggle (optional)

### 30.7 @everyone / @here / @role Mentions
- Extend mention detection beyond `@username`
- `@everyone` — all server members, `@here` — online members, `@RoleName` — role members
- Permission-gated (new `mention_everyone` permission flag)
- Visual distinction in rendered messages (highlight background)

---

## Phase 31: Conversion & Growth

**Theme:** Fix the viral loop and onboarding to enable organic growth.
**Estimated effort:** 2-3 weeks
**Dependencies:** None (can run parallel with Phases 28-30)

### 31.1 Public Invite Preview Page
- Move `/invite/:code` to a public route (no auth required to view)
- Display: server name, server icon (or initial), member count, online count, description
- "Join" CTA → routes through registration with invite context preserved
- Post-registration auto-redirect back to invite acceptance

### 31.2 Post-Registration Onboarding Flow
- Dedicated `/users/check-email` interstitial after registration
- "Open Gmail" / "Open Outlook" deep link buttons
- "Resend email" button with 60s cooldown
- After email confirmation, multi-step onboarding:
  1. "Welcome to Flint" brand moment (spark animation)
  2. Avatar upload prompt
  3. "Create a server or join one" with templates + invite code input
  4. "Invite your friends" with copy-to-clipboard link

### 31.3 Server Templates
- Template selection on server creation: Creator Community, Gaming Group, Study Group, Blank
- Each pre-creates relevant channels (e.g., Creator: #announcements, #general, #vip-lounge, voice-hangout)
- Template descriptions explaining the use case

### 31.4 Server Discovery Directory
- Server owners can opt into public listing
- `/discover` route with categories, search, featured communities
- Server cards: name, icon, description, member count, activity indicator
- SEO-crawlable public pages

### 31.5 "Join a Server" Input
- "Join a Server" button next to "Add a Server" in server sidebar
- Modal with input field for invite codes or full URLs
- Reduces friction for word-of-mouth sharing

### 31.6 OAuth Registration (Google, GitHub)
- "Sign up with Google" and "Sign up with GitHub" buttons on registration
- Ueberauth integration
- Magic link remains as fallback
- Reduces registration time from ~2-8 minutes to ~5 seconds

### 31.7 Email Reengagement Digests
- Daily/weekly digest: "You have X unread messages in Server Y. @user mentioned you."
- Oban scheduled jobs
- Unsubscribe per digest type
- HTML email with Flint branding

### 31.8 Branded Email Templates
- HTML templates with Flint spark logo, ember orange accent, warm-dark header
- "Hey {username}" addressing (not email)
- Proper sender: `{"Flint", "noreply@flint.chat"}`

### 31.9 Analytics Infrastructure
- Plausible or Umami (privacy-first)
- Key events: registration, email confirmed, first server joined, first message sent, invite copied
- UTM parameter capture on registration
- Conversion funnel dashboard

---

## Phase 32: Brand & Marketing Polish

**Theme:** Every touchpoint reinforces the Flint brand.
**Estimated effort:** 1-2 weeks
**Dependencies:** Phase 31 (onboarding flow)

### 32.1 Landing Page Product Screenshots
- Hero screenshot or 30s looping video of the chat UI in action
- Show warm-dark theme, messages flowing, voice channel active
- Mobile-responsive image/video treatment

### 32.2 Landing Page Privacy Section
- "Your community, your data" section
- Three points: no face scans, no government ID, no third-party surveillance
- Capitalize on Discord age verification crisis

### 32.3 Landing Page Social Proof
- Alpha user metrics ("X communities, Y messages sent")
- 2-3 creator testimonials (even from alpha testers)
- Product screenshot carousel

### 32.4 Landing Page Copy Refinement
- Subheadline: "Chat, voice, and monetization in one place. No more duct tape."
- Final CTA: brand-aligned language ("Light your first fire" / "Strike up your community")
- Add "For members" section addressing the 99% who aren't server owners

### 32.5 Branded Error Pages
- Custom 404/500 with spark animation
- Warm copy: "This page got lost in the dark. Let's get you back to the fire."
- Navigation back to `/` or `/chat`

### 32.6 Empty State Personality Pass
- Rewrite all empty states with Flint brand voice
- Use `font-display` italic per design guidelines
- Add spark mark as visual element
- "No channels yet" → "Every fire needs a spark — create your first channel."

### 32.7 Dynamic Page Titles
- `assign(:page_title, ...)` in each LiveView mount
- "Flint — #general", "Flint — DMs", "Flint — Server Settings"

### 32.8 SEO Foundation
- `sitemap.xml` + `robots.txt` + `llms.txt` with sitemap reference
- JSON-LD SoftwareApplication schema
- Canonical URL tags
- Fix `og:image` to absolute URL
- Add missing `og:url`, `twitter:title`, `twitter:description`

### 32.9 Disconnect/Reconnect Copy
- "Lost the signal. Reconnecting..." with ember spinner
- Replace Phoenix default copy with Flint voice

---

## Phase 33: Community Management

**Theme:** Give server owners the tools to build and manage thriving communities.
**Estimated effort:** 3-4 weeks
**Dependencies:** Phase 30.3 (context menus for role management UX)

### 33.1 Custom Role Creation & Management
- Role management panel in server settings
- Create role: name, color picker, permission checkboxes, position/hierarchy
- Edit, reorder, delete roles
- Visual role hierarchy display
- The Role schema already supports arbitrary roles; this is primarily UI

### 33.2 Per-Channel Permission Overrides
- Channel settings panel with role-by-role permission toggles
- Permissions: View, Send, Attach Files, Manage Messages
- Enables: announcement channels, VIP-only channels, paid-tier-exclusive channels
- New `channel_permissions` join table

### 33.3 Channel Categories
- Category schema: name, position, server_id
- Channels belong to a category
- Collapsible category groups in sidebar
- Drag-and-drop reordering (or up/down arrows initially)

### 33.4 Channel Descriptions/Topics
- Description field on Channel schema
- Displayed in channel header (truncated, expandable on click)
- Editable by manage_channels permission holders

### 33.5 Server Icon Upload
- Image upload on server creation and in server settings
- Reuse existing avatar upload infrastructure
- Display as 48px rounded icon in server sidebar, invite page, discovery

### 33.6 Announcement Channel Type
- New channel type: write-restricted to specific roles, all can read/react
- Optional push notification priority flag for new posts

### 33.7 Welcome System
- Configurable welcome message (DM or channel post on join)
- Rules acceptance gate (optional)
- Auto-assign roles on join (beyond default "member")

### 33.8 Moderation Tools
- Timeout/mute (temporary restriction, configurable duration)
- Slow mode (per-channel message rate limit)
- Auto-moderation: word/phrase blocklist, link filtering
- Audit log: who did what, when (kick, ban, delete, settings change)

### 33.9 Server Unread Badges
- Aggregate unread counts per server
- White dot on server icon for unreads, red pill for mentions
- Computed from existing channel_reads data

---

## Phase 34: Voice & Video Completion

**Theme:** Complete the SFU implementation and deliver Discord voice/video parity.
**Estimated effort:** 4-6 weeks
**Dependencies:** Phase 24 partial work (ex_webrtc dep, IceConfig, Peer GenServer on `phase-24-voice-video-upgrades` branch)

### 34.1 TURN Server Configuration
- Deploy coturn or Rel TURN server
- Time-limited credentials via IceConfig module (already started)
- Push ICE config to VoiceChat hook via `push_event`
- Raises voice connectivity from ~70% to ~99%

### 34.2 Complete SFU Architecture
- Voice.Room GenServer (media routing hub)
- Voice.RoomSupervisor (DynamicSupervisor for room lifecycle)
- Registry-based room lookup by channel_id
- Single PeerConnection per client to SFU server
- Supervision tree under Application

### 34.3 VoiceChat Hook Rewrite
- Replace P2P mesh logic with SFU client
- Single upstream PeerConnection + track management
- Signaling via targeted PubSub (not broadcast to all users)

### 34.4 VAD Hysteresis and Debounce
- Hold-on timer (300ms above threshold to activate)
- Hold-off timer (600ms below threshold to deactivate)
- Configurable sensitivity threshold in UI
- Reduce server event load by ~90%

### 34.5 ICE Restart & Reconnection
- `pc.restartIce()` on connection failure
- Exponential backoff with 5 retry attempts
- "Reconnecting..." indicator in voice controls

### 34.6 Audio Device Selection
- `enumerateDevices()` on voice join
- Dropdown selectors in voice settings popover (mic, speaker)
- Store selection in localStorage
- `deviceId` constraint in getUserMedia

### 34.7 Pre-Join Voice Preview
- Modal on "Join Voice" click: mic level meter, device selection, "Join" / "Join Muted" buttons
- Verify microphone works before entering channel

### 34.8 RNNoise WASM Noise Suppression
- AudioWorklet with ~80KB WASM module (lazy-loaded)
- Processing node between getUserMedia and PeerConnection
- Toggle in voice settings
- Visual indicator when active

### 34.9 Camera Video
- Camera toggle button in voice channel view
- getUserMedia with video constraints
- CSS Grid layout (adaptive 1x1 to 5x5)
- Self-view with mirror

### 34.10 Screen Sharing
- "Share Screen" button in voice channel
- `getDisplayMedia()` with cursor and audio
- Presenter view layout (large screen share + small participant grid)

### 34.11 Simulcast
- 3-layer encoding (h/m/l)
- Server-side layer selection based on viewer count/bandwidth
- Munger-based SDP manipulation

### 34.12 Voice Quality Metrics
- `pc.getStats()` every 5 seconds
- RTT, packet loss, jitter extraction
- Color-coded signal strength icon in voice bar

### 34.13 Push-to-Talk for Web
- Configurable keyboard shortcut (default: hold Space when input not focused)
- `keydown`/`keyup` listeners on document
- Visual "transmitting" indicator

### 34.14 Mute Button Visual Clarity
- Distinct icons for muted vs unmuted states
- Red slash overlay on muted mic/speaker
- CSS scale animation on toggle for tactile feedback

---

## Phase 35: Creator Economy

**Theme:** Deliver the core value proposition — built-in monetization.
**Estimated effort:** 6-8 weeks
**Dependencies:** Phase 33 (custom roles, per-channel permissions required for gated access)

### 35.1 Stripe Connect Onboarding
- Server owner Stripe Connect account setup flow
- OAuth-based onboarding or Stripe Connect embedded components
- Creator payout configuration

### 35.2 Subscription Tiers
- Server-level subscription tiers (e.g., Free, Supporter $5/mo, VIP $15/mo)
- Tier → Role mapping (subscribers auto-assigned corresponding role)
- Per-channel access gating via role permissions

### 35.3 Paid Channel Access
- Channels gated behind specific subscription tiers
- Visual lock icon on gated channels for non-subscribers
- Upgrade prompt when attempting to access gated content

### 35.4 Tip Jar / One-Time Donations
- Quick tip button on server or creator profile
- Amount selection, Stripe Checkout session
- Creator receives minus platform fee
- Tip acknowledgment in chat (optional)

### 35.5 Creator Revenue Dashboard
- Earnings overview: MRR, subscriber count, tip total
- Subscriber list with join date and tier
- Payout history and upcoming payouts
- Revenue charts (daily/weekly/monthly)

### 35.6 Member Billing Portal
- View active subscriptions
- Upgrade/downgrade tier
- Cancel subscription
- Payment method management
- Invoice history

### 35.7 Community Analytics
- Member growth chart, daily active users
- Messages per channel, most active members
- Most reacted/replied messages
- Retention funnel
- Revenue analytics overlay

---

## Phase 36: Engagement & Retention

**Theme:** Features that create daily habits and make Flint indispensable.
**Estimated effort:** 3-4 weeks
**Dependencies:** Phase 33 (channel categories, roles)

### 36.1 Polls & Voting
- Poll creation from message input
- Multi-choice, single-choice, timed, anonymous options
- Real-time results display via PubSub
- Close/end poll for creator

### 36.2 Event Scheduling & Calendar
- Event creation: title, description, datetime, channel, RSVP
- Calendar view in server sidebar or dedicated panel
- Reminder notifications (15 min, 1 hour, 1 day before)
- Recurring events

### 36.3 Forum/Post Channels
- New channel type: each "message" is a post with title + body
- Own reply thread per post
- Sortable: newest, most discussed, most reacted
- Great for Q&A, bug reports, art showcases

### 36.4 Media Embeds (YouTube, Twitch, Spotify)
- Detect YouTube, Twitch, Spotify, SoundCloud URLs
- Render rich embeds with inline players via oEmbed API
- CSP adjustments for iframe embeds

### 36.5 User Status Selection
- Status dropdown in user info bar: Online, Idle, DND, Invisible, Custom (emoji + text)
- Persist to Presence metadata
- DND suppresses notifications

### 36.6 Per-Channel Notification Preferences
- Per-channel setting: All messages, Mentions only, Nothing
- Bell icon in channel header for quick toggle
- Stored in user_channel_settings table

### 36.7 Notification Center
- Unified inbox of all unreads, mentions, DMs across all servers
- Accessible from top of server sidebar
- Mark all as read, per-server grouping

### 36.8 Stage / Speaker Mode
- "Stage" voice channel type
- Speakers on stage, audience in listen-only
- Raise hand to request speaking
- Moderator grants/revokes speaker role
- Essential for AMAs, live podcasts, town halls

---

## Cross-Cutting: Component Extraction

Throughout all phases, extract reusable components to prevent the growing template duplication:

- `<.avatar user={user} size={:sm|:md|:lg}>` — currently copy-pasted 15+ times
- `<.modal id title>` — 8 modals with identical structure written from scratch
- `<.confirm_dialog>` — replaces `data-confirm`
- `<.context_menu>` — shared right-click/long-press menu
- `<.button variant={:primary|:secondary|:danger}>` — consistent button styles
- `<.badge count color>` — unread/mention indicators

---

## Cross-Cutting: Settings Architecture

Move account settings from the generic `Layouts.app` layout into the chat shell:

- Settings overlay within chat layout (like Discord)
- Sections: Account, Profile, Appearance, Notifications, Voice/Video, Keybinds
- Consistent Flint theming instead of breaking out to a plain page

---

## Phase Dependency Graph

```
Phase 28 (Foundation Polish) ──────────────┐
                                           ├── Phase 30 (Message Experience)
Phase 29 (Accessibility & Keyboard) ───────┘
                                                    │
Phase 31 (Conversion & Growth) ─── Phase 32 (Brand) │
                                                    │
Phase 33 (Community Management) ────────────────────┤
                                                    │
Phase 34 (Voice & Video Completion) ────────────────┤
                                                    │
                           Phase 35 (Creator Economy) ←── requires Phase 33
                                                    │
                           Phase 36 (Engagement & Retention) ←── requires Phase 33
```

Phases 28-29 and 31-32 can run in parallel.
Phases 30 and 33 can run in parallel.
Phase 34 is independent and can run anytime.
Phase 35 requires Phase 33 (roles + permissions).
Phase 36 requires Phase 33 (channel types).

---

## Priority Recommendation

**If resources are limited, the sequence that maximizes impact is:**

1. **Bug fixes** (B1-B7) — immediate
2. **Phase 28** (Foundation Polish) — perceived quality leap
3. **Phase 31** (Conversion & Growth) — unblocks organic growth
4. **Phase 33** (Community Management) — prerequisite for monetization
5. **Phase 35** (Creator Economy) — delivers the core value proposition
6. **Phase 29** (Accessibility) — compliance and power-user efficiency
7. **Phase 30** (Message Experience) — daily UX quality
8. **Phase 34** (Voice/Video) — feature parity
9. **Phase 32** (Brand Polish) — marketing readiness
10. **Phase 36** (Engagement) — retention mechanics

---

## Metrics to Track

| Metric | Current | Target |
|--------|---------|--------|
| Time to first message (new user) | ~2-8 min | < 60s |
| Invite-to-registration conversion | ~unknown (broken) | > 40% |
| D1 retention | ~unknown | > 30% |
| D7 retention | ~unknown | > 15% |
| WCAG AA compliance | Failing | Passing |
| Voice connection success rate | ~70% (STUN-only) | > 99% |
| Keyboard-accessible actions | 0 | 100% |
| Creator revenue (monthly) | $0 | Track from Phase 35 |
