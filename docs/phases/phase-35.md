# Phase 35: Advanced Safety & Enterprise

**Goal:** Enterprise-grade safety and compliance for large communities.

**Dependencies:** Phase 30 (base safety), Phase 34 (API enables moderation bots)

---

### 35.1: Server verification levels

**Schema:** `verification_level` integer on `servers` (default 0)
- Level 0: none
- Level 1: verified email
- Level 2: account age >5 minutes
- Level 3: server member >10 minutes
- Level 4: phone verified

**Modify:**
- `lib/chat_app/chat/server.ex` — add field
- `lib/chat_app/chat.ex` — `can_post?/2` checks verification level against user state
- `lib/chat_app_web/live/chat_live.ex` — enforce before message send; show requirement message
- `lib/chat_app_web/live/chat_live.html.heex` — verification level picker in server settings
- `priv/repo/migrations/TIMESTAMP_add_verification_level_to_servers.exs`

**Done when:**
- [ ] Server admin can set verification level
- [ ] Users below required level cannot post (read-only)
- [ ] Clear message tells user what they need to do

---

### 35.2: IP banning / fingerprinting

**Schema:** `ip_bans` table + `login_ip` on sessions
- `ip_bans`: `id`, `server_id` references `servers`, `ip_address` string, `banned_by_id` references `users`, `reason` string, timestamps
- Track IP on `user_tokens` or session table

**Create:**
- `lib/chat_app/chat/ip_ban.ex`
- `lib/chat_app/fingerprint.ex` — client-side canvas/WebGL hash collection; compare on join for ban evasion signals
- `priv/repo/migrations/TIMESTAMP_create_ip_bans.exs`

**Done when:**
- [ ] Moderator can IP-ban in addition to user ban
- [ ] Joining from banned IP shows ban message
- [ ] Fingerprint matching flags suspicious join (same fingerprint as banned user)

---

### 35.3: Phone verification

**Deps:** Twilio Verify API (or similar)

**Schema:** `phone_hash` string on `users`, `phone_verified` boolean

**Create:**
- `lib/chat_app/accounts/phone_verification.ex` — send code, verify code via Twilio

**Modify:**
- `lib/chat_app/accounts/user.ex` — add fields
- User settings: phone verification flow
- `priv/repo/migrations/TIMESTAMP_add_phone_to_users.exs`

**Done when:**
- [ ] User can verify phone number
- [ ] One account per phone number
- [ ] Phone stored as hash (not plaintext)
- [ ] Required for server verification level 4

---

### 35.4: AI-based content moderation

**Create:**
- `lib/chat_app/content_moderator.ex` — calls OpenAI Moderation API (or Perspective API) with message text; returns score per category (hate, violence, sexual, etc.)
- `lib/chat_app/workers/moderation_worker.ex` — Oban worker: score message async after creation; auto-flag if score > threshold; queue for human review if medium confidence

**Modify:**
- `lib/chat_app/chat.ex` — enqueue `ModerationWorker` after `create_message/2`
- `lib/chat_app_web/live/chat_live.html.heex` — flagged messages shown to moderators with review UI; per-server sensitivity setting

**Done when:**
- [ ] Messages scored asynchronously (non-blocking)
- [ ] High-confidence violations auto-flagged
- [ ] Medium-confidence queued for human review
- [ ] Server admin can adjust sensitivity threshold

---

### 35.5: Appeals process

**Schema:** `appeals` table
- `id`, `ban_id` references `bans`, `user_id` references `users`, `reason` text, `status` string (`pending`/`upheld`/`overturned`/`reduced`), `reviewer_id` references `users`, `resolution_note` text, timestamps

**Create:**
- `lib/chat_app/moderation/appeal.ex`
- `priv/repo/migrations/TIMESTAMP_create_appeals.exs`

**Modify:**
- `lib/chat_app/accounts/user_notifier.ex` — send appeal link email on ban
- `lib/chat_app_web/live/appeal_live.ex` — appeal form (reason, context)
- `lib/chat_app_web/live/chat_live.html.heex` — appeals queue in mod panel; resolve: uphold, overturn (unban), reduce (convert to timeout)

**Done when:**
- [ ] Banned user receives email with appeal link
- [ ] Appeal form submits reason and context
- [ ] Moderators see appeals queue
- [ ] Overturn unbans the user; reduce converts to timeout

---

### 35.6: Teen safety defaults (advanced COPPA)

Extends Phase 30C.14 basic DOB gate.

**Modify:**
- `lib/chat_app/accounts.ex` — `teen?/1` checks if user is 13-17 based on encrypted DOB
- `lib/chat_app/direct_messages.ex` — teen default: `dm_policy = "nobody"` (friends only once friend system exists)
- `lib/chat_app_web/live/chat_live.ex` — teen users: no NSFW channels, no server discovery, restricted search
- `lib/chat_app_web/live/discovery_live.ex` — hide from teen users

**Done when:**
- [ ] 13-17 users get friends-only DMs by default
- [ ] Teen users cannot access NSFW channels
- [ ] Teen users cannot browse server discovery
- [ ] Settings clearly indicate teen safety mode

---

### 35.7: DMCA takedown process

**Schema:** `dmca_claims` table
- `id`, `claimant_name` string, `claimant_email` string, `content_url` string, `description` text, `status` string, timestamps

**Create:**
- `lib/chat_app/moderation/dmca_claim.ex`
- `lib/chat_app_web/live/dmca_live.ex` — public `/dmca` page with takedown request form; admin review queue
- `priv/repo/migrations/TIMESTAMP_create_dmca_claims.exs`

**Done when:**
- [ ] `/dmca` page with takedown request form
- [ ] Claims stored and reviewable by admin
- [ ] Flagged content can be auto-removed
- [ ] Counter-notification flow available

---

### 35.8: Vanity invite URLs

**Schema:** `vanity_slug` string (unique) on `servers`

**Modify:**
- `lib/chat_app/chat/server.ex` — add field with uniqueness validation
- `lib/chat_app_web/router.ex` — route `/:slug` resolving to server invite (checked before other catch-all routes)
- Pro gating: only servers owned by Pro users
- `priv/repo/migrations/TIMESTAMP_add_vanity_slug_to_servers.exs`

**Done when:**
- [ ] Pro server owner can set vanity slug
- [ ] `flint.cx/myserver` resolves to invite page
- [ ] Slug uniqueness enforced
- [ ] Non-Pro servers cannot set vanity slug

---

### 35.9: Server boosting

**Schema:** `server_boosts` table
- `id`, `server_id` references `servers`, `user_id` references `users`, timestamps

**Modify:**
- `lib/chat_app/chat/server.ex` — `boost_count` integer, `boost_level` computed (L1: 2 boosts, L2: 7, L3: 14)
- `lib/chat_app/chat.ex` — `boost_server/2`, `unboost_server/2`
- `lib/chat_app_web/live/chat_live.html.heex` — boost button, level indicator, booster badge on members
- `priv/repo/migrations/TIMESTAMP_create_server_boosts.exs`

**Done when:**
- [ ] User can boost a server (requires Pro)
- [ ] Boost count and level visible
- [ ] Level perks unlock (L1: better audio, L2: banner, L3: vanity URL)
- [ ] Booster gets special badge/role

---

### 35.10: Transparency reports

**Create:**
- `lib/chat_app_web/live/transparency_live.ex` — public `/transparency` page: reports received, actions taken, content removed, appeals resolved; quarterly cadence

**Modify:**
- `lib/chat_app/moderation.ex` — `transparency_stats/1` aggregates report/appeal/removal counts per quarter

**Done when:**
- [ ] `/transparency` page shows quarterly safety metrics
- [ ] Metrics auto-calculated from reports and audit logs
- [ ] Page publicly accessible

---

### 35.11: Comprehensive test suite

**Modify:**
- `test/chat_app_web/live/chat_live_test.exs` — integration tests: send message, edit, delete, channel CRUD, role assignment, ban/kick, search, file upload
- `test/chat_app_web/live/dm_live_test.exs` — DM send, block, request flow
- `test/chat_app/chat_test.exs` — context function tests for all major operations

**Done when:**
- [ ] >80% coverage of critical user paths
- [ ] CI runs tests on every PR
- [ ] No flaky tests

---

### 35.12: Voice tests

**Create:**
- `test/chat_app/voice/room_test.exs` — test peer join/leave, media forwarding, simulcast layer selection

**Done when:**
- [ ] Room GenServer lifecycle tested (start, join, leave, terminate)
- [ ] Peer limit enforced in tests
- [ ] Media relay paths validated
