# Flint App Roadmap

**Last updated:** 2026-02-26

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

See [CHANGELOG.md](CHANGELOG.md) for full details on each phase.

- Phase 1: Authentication
- Phase 2: Data Model
- Phase 3: Discord-Dark Theme
- Phase 4: Chat UI
- Phase 5: Invite System + Presence + Routing
- Phase 6: Message Editing & Deletion
- Phase 7: User Presence Indicators
- Phase 8: Channel Management
- Phase 9: Roles & Permissions
- Phase 10: Server Settings
- Phase 11: File Uploads & Image Attachments
- Phase 12: User Profiles & Avatar Uploads
- Phase 13: Typing Indicators
- Phase 14: Emoji Reactions
- Phase 15: Direct Messages
- Phase 16: Threads & Replies
- Phase 17: Search
- Phase 18: Notifications
- Phase 19: Mobile Responsiveness
- Phase 20: Voice Chat
- Phase 21: Polish & Deferred Features
- Phase 22: Branding & Landing Page
- Phase 23: Desktop App (Tauri v2 Wrapper)
- Phase 24: Voice & Video Upgrades (SFU)
- Phase 26: Message Enhancements & UX Refresh
- Phase 27: Infrastructure & Quality
- Phase 28: Foundation Polish
- Phase 29: Rich Text Editor & @Mentions

---

## Current & Future Phases

Priority order driven by [COMPETITIVE_ANALYSIS.md](COMPETITIVE_ANALYSIS.md) — safety first, then UX parity, revenue, engagement, and finally developer ecosystem.

### Phase Dependency Graph

```
Phase 30 (Safety) ──────────────────┐
    │                                │
    ├─→ Phase 31 (UX)  ─────────────┤
    │                                ├──→ Phase 35 (Adv. Safety)
    ├─→ Phase 32 (Revenue) ─────────┤
    │       │                        │
    │       └─→ Phase 33 (Engage) ──┘
    │
    └─→ Phase 34 (Dev Platform) ────→ Phase 35
```

Phases 31, 32, and 34 can proceed in parallel after Phase 30. Phase 33 depends on Phase 32A infrastructure (Oban, S3). Phase 35 depends on learnings from all prior phases.

### Shared Infrastructure (Build Once, Use Everywhere)

| Component | First Needed | Used By |
|-----------|-------------|---------|
| Oban job queue | Phase 32A | Email, webhooks, digests, scanning, insights, reminders |
| S3 storage module | Phase 32A | File uploads, avatars, banners, emoji, stickers |
| Audit log system | Phase 30B | All mod actions, API writes, settings changes |
| Feature gate module | Phase 32B | Subscription gating, gradual rollout |
| Notification dispatch | Phase 32A | Web push, email, in-app — unified interface |

---

### Phase 30: Safety & Moderation (Pre-Launch Blockers)

**Goal:** Minimum viable trust & safety for public communities. **No public launch without these.**

**Why first:** Competitive analysis rates T&S at **1/10**. A single user can flood channels (no rate limiting), there's no automated defense against abuse (no AutoMod), users can't report content or block harassers, and uploaded files have zero scanning. Operating a public UGC platform without these creates legal liability (COPPA, DMCA, DSA).

Competitive analysis score: Trust & Safety **1/10** → target **5/10**

#### 30A: Rate Limiting & Basic Protections

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 1 | **Message rate limiting** | `Hammer` library (ETS-backed token bucket). Plug for HTTP + LiveView `handle_event` wrapper. 5 msg/5s per user per channel, 20 msg/60s global. Flash error on exceed. | New: `plugs/rate_limit.ex`, Modify: `chat_live.ex` send handler | M |
| 2 | **Blocked users** | `UserBlock` schema (blocker_id, blocked_id, unique index). Filter from: message display, DM creation, typing indicators, @mention suggestions. Block/unblock in user popover. | New: `user_block.ex`, `Accounts.block_user/2`, Modify: `chat_live.ex`, `dm_live.ex`, `chat.ex` queries | M |
| 3 | **DM consent / message requests** | `dm_policy` field on User (`:everyone` / `:server_members` / `:nobody`, default `:server_members`). `ConversationRequest` schema with pending/accepted/rejected. Pending DMs in separate "Message Requests" section. | New: migration, `conversation_request.ex`, Modify: `dm_live.ex`, `direct_messages.ex` | L |
| 4 | **Mention spam detection** | Max @mentions per message (default 10, configurable per server). Count mention nodes in TipTap output before insert. | Modify: `chat.ex` (validate), `chat_live.ex` (client warning), New: migration (server setting) | S |

#### 30B: Moderation Tools

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 5 | **User timeout/mute** | `Timeout` schema (user_id, server_id, expires_at, reason, moderator_id). Oban or GenServer for expiry. Timed-out users can read but not send/react/join voice. Duration picker: 60s → 28d. | New: `timeout.ex`, `Chat.timeout_member/4`, `Chat.timed_out?/2`, Modify: `chat_live.ex`, member list UI | L |
| 6 | **AutoMod keyword/regex filtering** | `AutoModRule` schema (server_id, rule_type [:keyword, :regex, :mention_spam, :link_filter], pattern, action [:block, :flag, :timeout], enabled). Evaluate in `Chat.create_message/2` pipeline. Server settings UI for rule CRUD. | New: `auto_mod_rule.ex`, `auto_mod.ex` engine, Modify: `chat.ex`, server settings UI | XL |
| 7 | **Audit logging** | `AuditLog` schema (server_id, actor_id, action enum, target_type, target_id, changes jsonb, metadata jsonb). Log: ban, kick, timeout, message_delete, role_change, channel CRUD, settings change, automod rule change. Searchable panel in server settings. | New: `audit_log.ex`, `AuditLog.log/4`, Modify: all mod action callsites | L |
| 8 | **User reporting system** | `Report` schema (reporter_id, server_id, target_type [:message, :user], target_id, reason enum, description, status, reviewer_id). Report button on messages + user profiles. Mod queue panel in server settings. | New: `report.ex`, `Moderation.create_report/3`, Modify: message actions, user popover, server settings | L |
| 9 | **Bulk message purge** | `Chat.purge_messages/3` — last N, by user, or date range. Broadcasts deletes. Requires `manage_messages` permission. Audit logged. | Modify: `chat.ex`, `chat_live.ex` (purge UI), audit log | M |

#### 30C: Account Security & Content Safety

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 10 | **Two-factor authentication (2FA)** | `NimbleTOTP`. Add `totp_secret` (encrypted) + `totp_enabled` to User. Setup: generate secret → QR code → verify first code. Login: password then TOTP prompt. 10 single-use recovery codes (hashed). | New: `totp_live.ex`, migration, Modify: `user_session_controller.ex`, `user_auth.ex` | XL |
| 11 | **NSFW channel gating** | `nsfw` boolean on Channel. Age-confirmation modal on first visit (store ack in `channel_reads`). Blurred in sidebar by default. Server setting to enable/disable. | New: migration, Modify: `channel.ex`, `chat_live.ex` (gate + modal), sidebar | M |
| 12 | **Upload content scanning** | ClamAV via `clamxir` or HTTP to `clamd` for malware. Scan synchronously before storing. Reject failures with error. PhotoDNA or hash-matching for CSAM (cloud API). | New: `content_scanner.ex`, Modify: upload handler in `chat_live.ex` | L |
| 13 | **Anti-raid mode** | Track join velocity per server (joins/min). Auto-trigger at threshold (default 10 joins/min, configurable). Pause new joins, require verified email, notify owner. Auto-expire 15min or manual disable. | New: `anti_raid.ex` GenServer, migration, Modify: `invite_live.ex` | L |
| 14 | **Age gate (basic COPPA)** | DOB on registration. Under-13 blocked. Store DOB encrypted, never display. Basic legal compliance — advanced teen safety defaults deferred to Phase 35. | Modify: registration form, `accounts.ex` (validate age), migration (encrypted DOB on users) | M |

**Success criteria:** Cannot flood channels, blocked users hidden, DMs require consent, mod tools functional, 2FA available, uploads scanned, under-13 registration blocked.

---

### Phase 31: Core UX Parity

**Goal:** Close the UX gaps Discord users would immediately notice.

**Why now:** Messaging UX rated **6/10** — functional but unpolished. No keyboard shortcuts, flat channel lists, no per-channel permissions, no accessibility.

**Dependencies:** None (can run in parallel with Phase 30)

Competitive analysis score: Core Messaging UX **6/10** → target **8/10**

#### 31A: Navigation & Keyboard

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 1 | **Keyboard shortcuts system** | Global keydown listener (JS hook). `Ctrl/Cmd+K` → quick switcher, `Esc` → close modals / mark read, `Up` → edit last, `Ctrl+Shift+M` → mute. Help modal on `?`. | New: `keyboard-shortcuts.js` hook, help modal, Modify: `chat_live.ex`, template | M |
| 2 | **Quick Switcher (Cmd+K)** | Modal: searchable channels, servers, DMs, users. Fuzzy search via `String.jaro_distance/2` or client-side. Recent items first. Arrow keys + Enter nav. | New: quick switcher component, `Chat.quick_search/2`, JS fuzzy matching | L |
| 3 | **Context menus (right-click)** | Custom context menu component (positioned div on `contextmenu` event). Message: reply, edit, delete, pin, copy, report. Channel: mark read, mute, edit. User: profile, DM, block, kick, ban, roles. | New: `context-menu.js` hook, menu components, Modify: message/channel/member rendering | L |
| 4 | **Mark channel/server as read** | Update `channel_reads.last_read_at` to now. Right-click channel → "Mark as Read". Right-click server → "Mark All as Read". `Esc` on current channel. | Modify: `chat.ex` (mark_server_read/2), `chat_live.ex`, context menu | S |

#### 31B: Channel Organization

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 5 | **Channel categories** | `ChannelCategory` schema (server_id, name, position, collapsed per-user). Channels get `category_id` FK. Sidebar renders collapsible groups. Drag-to-reorder. Uncategorized at top. (Deferred from Phase 25B) | New: `channel_category.ex`, migration, Modify: sidebar, `chat.ex` | L |
| 6 | **Per-channel permission overrides** | `ChannelOverride` schema (channel_id, role_id/user_id, allow int, deny int). Effective = (role & ~deny) \| allow. Enables private channels. Channel settings panel for overrides. | New: `channel_override.ex`, migration, Modify: `permissions.ex`, `chat.ex` (filter visible), channel settings | XL |
| 7 | **Slow mode** | `slowmode_seconds` on Channel (0=off, 5/10/30/60/120/300/600). Track last msg time per user per channel (ETS). Reject before cooldown. Countdown in input. Admin bypass. | Modify: `channel.ex`, migration, `chat_live.ex` (enforce + timer), channel settings | M |
| 8 | **Per-channel notification controls** | `ChannelNotificationSetting` schema (user_id, channel_id, level: all/mentions/none). Default: all. Override in channel header dropdown. Respect in notification dispatch. (Deferred from Phase 25B) | New: schema, migration, Modify: notification logic, channel header UI | M |

#### 31C: Message Experience

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 9 | **Message timestamp grouping** | Group consecutive messages from same author within 5min. First: full header. Subsequent: compact (no avatar/name, hover for time). Relative timestamps ("Today at 3:42 PM"). Date separators between days. | Modify: `chat_live.html.heex` (compare prev message author/time), CSS compact messages | M |
| 10 | **Syntax highlighting in code blocks** | `highlight.js` (lazy-loaded). Detect language from ` ```lang ` fences. Apply via MutationObserver or hook. Languages: elixir, js, python, rust, sql, html, css, json, bash. | New: npm highlight.js, `code-highlight.js` hook, Modify: markdown rendering | M |
| 11 | **Spoiler tags** | Parse `\|\|text\|\|` → `<span class="spoiler">`. CSS: blurred by default, click to reveal. Client-side reveal state. Also on images/embeds. | Modify: `markdown.ex` (spoiler regex), `app.css`, JS click handler | S |
| 12 | **"Jump to reply" navigation** | Click quoted reply → scroll to original. JS `scroll-to-message` event + highlight flash. Handle original outside loaded window (fetch + scroll). (Deferred from Phase 25A) | Modify: `chat_live.html.heex` (reply quote), JS scroll handler | S |

#### 31D: Search & Accessibility

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 13 | **Full-text search upgrade** | `tsvector` column on messages (generated, GIN indexed). Replace ILIKE with `to_tsquery`. Operators: `from:user`, `in:channel`, `has:file`, `has:link`, `before:date`, `after:date`. Highlight matches. (Deferred from Phase 27) | New: migration (tsvector + GIN + trigger), Modify: `chat.ex` search, search UI | XL |
| 14 | **Search: date range filter** | From/to date pickers in search modal. Pass as params to `Chat.search_messages/3`. (Deferred from Phase 25A) | Modify: `chat.ex` (date filter), search modal UI | S |
| 15 | **Search: highlight matched text** | Wrap matched terms in `<mark>` in search results. (Deferred from Phase 25A) | Modify: search result rendering | S |
| 16 | **Accessibility pass** | ARIA roles on sidebar (navigation), channels (list), messages (log, article). Focus trapping in modals. Skip-to-content link. Keyboard nav for message actions. `aria-live` for new messages. Alt text on images. (Deferred from Phase 27) | Modify: all templates (ARIA), modals (focus trap), `app.css` (focus-visible) | L |
| 17 | **Presence count on server list** | Online member count badge on server icons. Leverage existing `Presence.list/1`. (Deferred from Phase 25A) | Modify: sidebar server icons, `chat_live.ex` (track counts) | S |
| 18 | **Active "talking" indicator** | Visual indicator for who's speaking in voice. Green ring animation synced to VAD state from SFU. (Deferred from Phase 27) | Modify: voice channel UI, VoiceChat hook (broadcast VAD state) | M |
| 19 | **Thread unread tracking** | Track thread reads separately. Badge on thread indicator when unread replies. Mark read on thread panel open. (Deferred from Phase 25B) | Modify: `channel_read.ex` or new schema, `chat_live.ex`, thread indicators | M |
| 20 | **Theme toggle (dark/light)** | Minimum: dark (current) + light mode. System preference detection via `prefers-color-scheme`. Toggle in user settings. Store preference. Swap CSS custom properties. | Modify: `app.css` (light theme tokens), user settings, `root.html.heex` (theme class) | M |

**Success criteria:** Cmd+K opens switcher, right-click context menus, collapsible channel categories, private channels via overrides, consecutive messages grouped, code blocks highlighted, FTS supports operators, core WCAG 2.1 AA, dark/light theme toggle.

---

### Phase 32: Revenue & Growth

**Goal:** Establish functioning revenue streams and organic growth mechanics.

**Why now:** Monetization rated **1/10**. Stripe Connect foundation exists but no consumer purchase path, no subscriptions, no way to reach users outside the app (no web push, no production email), no organic discovery.

**Dependencies:** Phase 30 (safety must be in place before public launch / growth)

Competitive analysis score: Monetization & Growth **1/10** → target **5/10**

#### 32A: Infrastructure for Growth

These are prerequisites for everything else in Phases 32-35.

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 1 | **Durable job queue (Oban)** | Reliable background jobs with retries, scheduling, observability. Replace `Task.Supervisor`. Use for: email, scanning, digests, webhooks, insights, reminders. (Deferred from Phase 27) | New: Oban config, migration, worker modules under `workers/`, Modify: `link_preview_fetcher.ex`, email delivery | L |
| 2 | **Production email delivery** | Configure Swoosh adapter for production (SES, Postmark, or Resend). Verify sender domain. Templates: magic link, verification, password reset, digest, report notification. Deliver via Oban. | Modify: `config/runtime.exs`, `user_notifier.ex`, New: `email_worker.ex` | M |
| 3 | **Cloud file storage (S3)** | Migrate from local filesystem to S3-compatible. Presigned upload URLs (browser → S3 direct). Presigned download URLs with expiry. CDN for cached delivery. Migration script for existing files. (Deferred from Phase 27) | New: `storage.ex` (S3 client), config, Modify: upload handling in `chat_live.ex`, `user_profile_live.ex` | L |
| 4 | **Production deployment** | Docker multi-stage build (Elixir release). Kubernetes manifests (Kustomize). GitHub Actions CI/CD. Health check endpoint. See `docs/plans/2026-02-24-infrastructure-design.md`. (Deferred from Phase 27) | New: `Dockerfile`, `k8s/`, `.github/workflows/deploy.yml`, Modify: `config/runtime.exs` | XL |
| 5 | **Web Push notifications** | Service Worker + VAPID keys. `PushSubscription` schema (user_id, endpoint, keys). Subscribe on app load. Deliver via `web_push` + Oban. Types: DM, @mention, reply. Respect per-channel settings. | New: `service-worker.js`, `push_subscription.ex`, `push_worker.ex`, migration, Modify: `chat_live.ex` | L |

#### 32B: Subscription & Payments

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 6 | **Complete Stripe checkout flow** | Products + Prices (Stripe Dashboard). Checkout Sessions for subscription. Customer portal for management. Webhook handlers: `invoice.paid`, `subscription.updated`, `subscription.deleted`. Store `stripe_customer_id` + `subscription_status` on User. | Modify: `billing.ex`, `stripe_webhook_controller.ex`, migration, New: `subscription_live.ex` (pricing + checkout) | XL |
| 7 | **Platform subscription tiers (Flint Pro)** | Free + Flint Pro ($4.99/mo, $49.99/yr). Pro: 50MB uploads (vs 8MB), unlimited custom emoji (vs 50), HD screen share (1080p vs 720p), animated avatar, profile banner, extended search. Tier badge in profile/member list. | Modify: upload validation, emoji limits, screen share, New: subscription settings, tier comparison | L |
| 8 | **Feature gating (premium)** | `Accounts.has_pro?/1` checking `subscription_status == :active`. Gates at: upload size, emoji count, screen share resolution, avatar animation, profile banner. Soft upgrade prompts ("Upgrade to Flint Pro for..."). | New: `feature_gate.ex`, Modify: gated callsites | M |
| 9 | **Creator subscription tiers** | Complete the Stripe Connect consumer-facing flow. Creators set up tiers (via server settings). Subscribers pay per-server (monthly). 90/10 split. Subscriber role auto-assigned. Gated channels for subscribers. Builds on existing `billing.ex` Connect foundation. | Modify: `billing.ex`, New: `server_subscription.ex`, `creator_tier.ex`, subscriber checkout flow, server settings tier management | XL |

#### 32C: Growth Mechanics

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 10 | **User onboarding flow** | First-login detection (new session + no servers). Welcome modal: display name, avatar, create/join server. Server creation wizard with templates (Gaming, Study Group, Creator — pre-configured channels). Tooltips on first use. | New: onboarding component, server templates (seeded), Modify: `chat_live.ex` | L |
| 11 | **Server discovery directory** | Servers opt-in (setting: `discoverable` bool + `category` enum + `description`). Discovery page: category filter, search, member count sort. Preview cards (banner, name, description, counts). Join button. | New: `discovery_live.ex`, migration, `Chat.list_discoverable_servers/1`, Modify: server settings, router | L |
| 12 | **Email notification digests** | Oban scheduled job (daily/weekly per user pref). Content: unread DMs, mentions, activity summary. Only send if unread content. Unsubscribe link. | New: `digest_worker.ex`, email template, migration (user pref), Modify: user settings | M |
| 13 | **Invite tracking & analytics** | Add `uses_count`, `created_by`, `expires_at`, `max_uses` to invite codes. Track which invite each membership came from (`invited_via`). Server settings: invite analytics. | Modify: `chat.ex`, `invite_live.ex`, migration, server settings | M |
| 14 | **Server insights dashboard** | Aggregate: DAU/WAU/MAU, messages/day, member growth, retention, top channels, peak hours. Daily snapshots via Oban. Dashboard in server settings (owner/admin). | New: `server_insight.ex`, `insights_worker.ex`, dashboard component, migration | L |
| 15 | **Referral system** | Referral codes per user. Credit on successful referral (e.g. 1 week Pro free). Track referral → registration → activation. Referral dashboard in user settings. | New: `referral.ex` schema, migration, referral tracking logic, Modify: registration flow, user settings | M |
| 16 | **Database read replicas / caching** | Horizontal scalability. Ecto read replica config. ETS or Redis caching for hot paths (presence counts, unread counts). Currently single PG instance, pool size 10. (Deferred from Phase 27) | Modify: `repo.ex` config, hot query paths | L |

**Success criteria:** Oban running, production emails deliver, S3 uploads, Stripe checkout → Pro subscription, web push works, onboarding flow, discovery directory, digests reaching lapsed users.

---

### Phase 33: Engagement Layer

**Goal:** Transform Flint from a chat tool into a community hangout.

**Why now:** Engagement rated **3/10**. Discord's stickiness comes from the "fun layer" — GIFs, polls, events, rich profiles. Not core infrastructure, but drives retention and daily engagement.

**Dependencies:** Phase 32A (Oban for background jobs, S3 for media storage)

Competitive analysis score: Community Engagement **3/10** → target **6/10**

#### 33A: Expression & Fun

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 1 | **GIF picker (Tenor API)** | Tenor API integration (free tier). GIF button in message input → search modal with trending + search. Insert as Tenor URL embed. Auto-play inline in messages. | New: `tenor.ex` API client, GIF picker component, Modify: message input, message rendering | M |
| 2 | **Polls** | `Poll` schema (message_id, question, multi_select, expires_at). `PollOption` (poll_id, text). `PollVote` (poll_id, option_id, user_id, unique). Poll card in messages. Real-time counts via PubSub. | New: `poll.ex`, `poll_option.ex`, `poll_vote.ex`, migrations, poll component, Modify: message compose, rendering | L |
| 3 | **Custom status (text + emoji)** | `custom_status` (max 128 chars) + `status_emoji` on User or Presence meta. Display in member list, popover, DM list. Status picker in user info bar. Optional auto-expiry. | Modify: Presence meta, user info bar, member list, user popover, migration | M |
| 4 | **Display names / server nicknames** | `nickname` on Membership. Display priority: nickname > display_name > username. Set via member settings or admin. "aka username" on hover. | Modify: `membership.ex`, migration, all username rendering, member settings | M |

#### 33B: Community Structure

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 5 | **Welcome screen / server guide** | Server setting: welcome content (markdown, featured channels, rules). Shown on first visit. "Done" button to complete. | New: migration, welcome component, Modify: `invite_live.ex`, `chat_live.ex` | M |
| 6 | **Rules screening / membership gating** | `require_rules_acceptance` bool + `rules_text` on server. On join: show rules → scroll + agree. `rules_accepted_at` on membership. Gate access until accepted. | Modify: `membership.ex`, migration, `invite_live.ex`, `chat_live.ex`, server settings | M |
| 7 | **Forum channels** | New channel type `:forum`. List of posts (threads) instead of message stream. Post = title + body. Threaded replies. Sort by latest/created/most replies. Tags for categorization. | New: `forum_post.ex` or extend Message, migration, forum view, Modify: `chat_live.ex`, `chat.ex` | XL |
| 8 | **Scheduled events with RSVP** | `ServerEvent` schema (server_id, channel_id, title, description, start/end time, creator_id, interested_count). RSVP tracking. Event card in sidebar + header. Reminder via Oban (15min before). | New: `server_event.ex`, migration, events UI, `event_reminder_worker.ex`, Modify: sidebar | L |
| 9 | **Group DMs** | Extend DM to 2-10 participants. `Conversation` + `ConversationMember` already exist — lift 2-person limit. Group name + icon. Add/remove members. Leave group. (Deferred from Phase 25B) | Modify: `direct_messages.ex`, `dm_live.ex`, conversation creation modal | L |
| 10 | **Community onboarding (role/channel selection)** | On join: new members select interest roles and preferred channels. Personalizes sidebar. Server setting to configure selectable roles/channels. Distinct from first-login onboarding (Phase 32C #10). | New: join onboarding component, migration (selectable roles config), Modify: `invite_live.ex`, `chat_live.ex` | M |

#### 33C: Rich Profiles & Server Branding

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 10 | **Server banner / description** | `banner_url` + `description` (500 chars) on Server. Banner at top of sidebar. Description in header tooltip + discovery card. | Modify: `server.ex`, migration, server settings, sidebar, discovery | M |
| 11 | **Profile badges** | `Badge` schema (name, icon, description). `UserBadge` join table. Auto-award: "Early Adopter", "Flint Pro", "Server Owner". Display on profile + popover. | New: `badge.ex`, `user_badge.ex`, migrations, badge component, auto-award logic | M |
| 12 | **Stage channels** | Channel type `:stage`. Presenter/audience model: only speakers unmute. Hand-raise queue. Mod controls: invite to speak, move to audience. Integrates with SFU — presenters `sendrecv`, audience `recvonly`. | Modify: `channel.ex`, `voice/room.ex` (role-based media), New: stage UI, hand-raise system | XL |
| 13 | **Stickers** | Sticker packs (server custom + platform). `Sticker` schema. Upload by admins. Send as standalone message type. Sticker picker. Pro-only animated stickers. | New: `sticker.ex`, migration, sticker picker, Modify: message rendering, compose UI | L |
| 14 | **Soundboard** | Per-server audio clips. `SoundboardClip` schema. Admin upload (max 5s, 1MB). Play in voice channel (inject into SFU mix). Soundboard panel in voice UI. | New: `soundboard_clip.ex`, migration, soundboard UI, Modify: `voice/room.ex` (clip injection) | L |
| 15 | **Announcement channels** | Channel type `:announcement`. Cross-server following: other servers can "follow" an announcement channel → messages auto-forwarded. | New: `channel_follow.ex`, announcement forwarding logic, Modify: `channel.ex`, `chat.ex` | L |
| 16 | **Connected accounts (Spotify, GitHub)** | OAuth connections to external services. Display on profile. `ConnectedAccount` schema (user_id, provider, external_id, metadata). | New: `connected_account.ex`, OAuth flows per provider, profile display | M |
| 17 | **Avatar decorations & profile effects** | Cosmetic overlays on avatars (frames, animations). `AvatarDecoration` schema. Purchasable via digital goods shop or included in Pro. Profile effects (animated banner, sparkle). | New: `avatar_decoration.ex`, decoration rendering, Modify: avatar component, profile display | M |
| 18 | **Digital goods shop** | Storefront for cosmetic purchases: avatar decorations, profile effects, sticker packs. `ShopItem` schema. Stripe one-time payments. Inventory tracking per user. | New: `shop_item.ex`, `user_purchase.ex`, shop LiveView, Stripe payment integration, Modify: profile settings (equip items) | L |

**Success criteria:** GIF search works, polls show live results, custom statuses visible, nicknames work, welcome/rules gating, forum channels, events with RSVP, group DMs, stage channels.

---

### Phase 34: Developer Platform

**Goal:** Build external developer surface area — the deepest competitive moat.

**Why now:** Developer Platform rated **0.5/10**. Discord's 680K+ devs and 500K+ bots create network effects. This is a long-term investment — last in priority because it doesn't affect end-user experience directly and requires significant ongoing maintenance.

**Dependencies:** Phase 30 (rate limiting), Phase 32A (Oban for webhook delivery)

Competitive analysis score: Developer Platform **0.5/10** → target **4/10**

#### 34A: REST API Foundation

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 1 | **API token authentication** | `ApiToken` schema (user_id, token_hash, name, scopes[], last_used_at, revoked_at). Crypto-random tokens. Auth via `Authorization: Bearer <token>`. Token management in user settings. Scope-based access (read, write, admin). | New: `api_token.ex`, migration, `plugs/api_auth.ex`, token management UI, Modify: `router.ex` | L |
| 2 | **API rate limiting** | `Hammer` per-token. 50 req/s global, lower for writes. Headers: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`. 429 + `Retry-After`. | New: `plugs/api_rate_limit.ex`, Modify: API pipeline | M |
| 3 | **REST API v1 — Read** | `GET /api/v1/servers`, `/servers/:id`, `/servers/:id/channels`, `/channels/:id/messages` (paginated), `/servers/:id/members`, `/users/me`. JSON views. Respects permissions. | New: `controllers/api/v1/` (server, channel, message, member, user), Modify: `router.ex` | L |
| 4 | **REST API v1 — Write** | `POST /channels/:id/messages`, `PATCH /messages/:id`, `DELETE /messages/:id`, `POST /servers/:id/channels`, `POST /members/:id/roles`. Uses existing context functions + PubSub broadcast. | Modify: API controllers (write actions), permission checks | L |

#### 34B: Bot Infrastructure

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 5 | **Bot accounts** | `bot` boolean + `bot_owner_id` FK on User. No password/email verification. `[BOT]` badge. Created via developer settings. Bot-specific tokens + scopes. Auto-join via invite or owner action. | New: migration, bot creation UI, Modify: `accounts.ex`, member list, auth | L |
| 6 | **Outgoing webhooks** | `Webhook` schema (server_id, channel_id, url, secret, events[], active). Events: message_created/updated/deleted, member_joined/left. Deliver via Oban + HMAC-SHA256 signature. 3 retries with backoff. Management in server settings. | New: `webhook.ex`, migration, `webhook_worker.ex`, `webhooks.ex` (dispatch + sign), Modify: PubSub handlers, server settings | L |
| 7 | **OAuth2 provider** | Authorization code flow. `OAuthApplication` (client_id, client_secret_hash, redirect_uris, name, icon). `OAuthGrant` + `OAuthAccessToken`. `/oauth/authorize` + `/oauth/token` endpoints. Consent screen. | New: OAuth schemas, migrations, `oauth_controller.ex`, authorize LiveView | XL |

#### 34C: Real-time & Interactions

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 8 | **WebSocket Gateway** | Phoenix Channel at `wss://app.flint.cx/gateway`. Auth via bot token. Events: message_create/update/delete, presence_update, typing_start, voice_state_update. Subscribe to servers/channels. Heartbeat. | New: `gateway_channel.ex`, `gateway_socket.ex`, Modify: PubSub handlers | XL |
| 9 | **Slash commands** | `SlashCommand` schema (application_id, name, description, options jsonb). Register per-server or global. `/command` trigger in input → autocomplete → execute → HTTP callback to app. Response: ephemeral or channel message. | New: `slash_command.ex`, migration, registration API, autocomplete in TipTap, interaction dispatch | XL |
| 10 | **Message components** | Buttons (primary/secondary/danger/link), select menus, text input modals. JSON structure in message metadata. Click → HTTP callback to app → update message. Ephemeral responses. | New: `message_components.ex`, interaction handler, Modify: message rendering, message schema (components jsonb) | XL |
| 11 | **Gateway intents system** | Bots subscribe to specific event categories (messages, presence, members, voice). Reduces unnecessary event traffic. Intent flags on bot token / connection. | Modify: `gateway_channel.ex` (filter events by intent), bot token schema (default intents) | M |
| 12 | **Bot voice connections** | Bots connect to voice channels via Gateway. Receive/send audio streams. Enables music bots, transcription bots. Requires decoupling voice from LiveView PIDs. | Modify: `voice/room.ex` (accept bot peers), `gateway_channel.ex` (voice events), New: bot voice connection handling | XL |

#### 34D: Developer Experience

| # | Feature | Approach | Key Files | Size |
|---|---------|----------|-----------|------|
| 11 | **Developer portal** | LiveView app management. Create/edit applications, OAuth credentials, webhooks, slash commands, usage analytics. User settings → "Developer". | New: `developer_live.ex`, application CRUD pages | L |
| 12 | **API documentation / OpenAPI** | OpenAPI 3.1 spec (YAML). Host at `/developers`. Interactive API explorer. Getting started guide, auth guide, bot tutorial. | New: `openapi.yaml`, docs pages, `/developers` route | L |
| 13 | **SDK / client libraries** | Published API contract. JS/TS client library (auto-generated from OpenAPI). Python library. Published to npm / PyPI. | New: separate repos, generated from OpenAPI spec | L |
| 14 | **App directory / marketplace** | Discoverable listing of third-party apps/bots. `AppListing` schema (application_id, description, category, install_count). Search + category browse. "Add to Server" button. | New: `app_listing.ex`, app directory LiveView, Modify: `router.ex`, developer portal (submit listing) | L |
| 15 | **Rich Presence / Activity SDK** | Apps report user activity (game, music, etc.) via Gateway. Display on profile + member list. `ActivityStatus` in Presence meta. SDK helpers for common activity types. | Modify: Presence meta (activity fields), member list, profile display, New: activity SDK docs | M |

**Success criteria:** External clients authenticate + fetch data, messages via API appear in real-time, bots join servers, webhooks deliver, WebSocket Gateway streams events, OAuth2 works, developer portal usable.

---

### Phase 35: Advanced Safety & Enterprise

**Goal:** Enterprise-grade safety and compliance for large communities.

**Dependencies:** Learnings from Phase 30 (base safety), Phase 34 (API enables moderation bots)

| # | Feature | Approach | Size |
|---|---------|----------|------|
| 1 | **Server verification levels** | Require: verified email (L1), account age >5min (L2), member >10min (L3), phone (L4). Server setting for minimum level. | M |
| 2 | **IP banning / fingerprinting** | Store IP on join + message. IP ban list per server. Canvas/WebGL/timezone fingerprint for ban evasion detection. | L |
| 3 | **Phone verification** | Twilio Verify API. Optional per-user, required at L4. Hashed phone (one account per phone). | M |
| 4 | **AI-based content moderation** | OpenAI Moderation API or Perspective API. Async scoring in pipeline. Auto-flag high confidence. Queue medium for human review. Per-server sensitivity. | L |
| 5 | **Appeals process** | Banned users receive email with appeal link. Appeal form (reason, context). Mod queue. Resolve: uphold, overturn, reduce to timeout. | M |
| 6 | **Teen safety defaults (advanced COPPA)** | Extends Phase 30C basic DOB gate. 13-17 accounts get: friends-only DMs, no server discovery, no NSFW channels, restricted search. ID verification option for age-disputed accounts. KOSA compliance review. | L |
| 7 | **DMCA takedown process** | `/dmca` page with request form. Store claims. Auto-remove flagged content. Counter-notification flow. Required for Section 512 safe harbor. | M |
| 8 | **Vanity invite URLs** | `flint.cx/yourbrand` — Pro servers. Unique slug on Server. Router resolves before invite code fallback. | S |
| 9 | **Server boosting** | Members boost (1 boost = 1 Pro perk). Tiers: L1 (2 boosts) = better audio, L2 (7) = banner, L3 (14) = vanity URL. Booster badge + role. | L |
| 10 | **Transparency reports** | Published safety metrics: reports received, actions taken, content removed, appeals resolved. Quarterly cadence. Public `/transparency` page. | M |
| 11 | **Comprehensive test suite** | LiveView integration tests: send/edit/delete, channels, roles, ban/kick, search, uploads, voice. Target: 80% coverage of critical paths. (Deferred from Phase 27) | XL |
| 12 | **Voice tests** | Validate voice data flow end-to-end. (Deferred from Phase 27) | L |

**Success criteria:** Verification levels restrict posting, ban evasion detectable, AI flags harmful content, appeals process works, teen safety defaults enforced, transparency reports published. Target: T&S 5/10 → 7/10.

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
- [ ] Embedded activities (Watch Together, games — Discord Activities equivalent)
- [ ] Animated emoji (premium gate — could slot into Phase 33A with stickers)
- [ ] A/B testing / experimentation framework (natural extension of Phase 32B feature gate)
- [ ] Spatial / 3D audio for voice channels
- [ ] End-to-end encryption (Signal protocol or similar)
- [ ] Message bookmarks / saved messages
