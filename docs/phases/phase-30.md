# Phase 30: Safety & Moderation

**Goal:** Minimum viable trust & safety for public communities. Pre-launch blocker.

**Dependencies:** None (can start immediately)

---

## 30A: Rate Limiting & Spam Prevention

### 30A.1: Message rate limiting

**Schema:** None

**Deps:** `{:hammer, "~> 6.0"}` in `mix.exs`

**Create:**
- `lib/chat_app_web/plugs/rate_limit.ex` — Hammer-based token bucket plug; configurable per-route limits

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — wrap `handle_event("send_message", ...)` with rate check; 5 messages per 5s per user per channel; flash error on exceed
- `lib/chat_app_web/live/dm_live.ex` — same rate check for DMs

**Done when:**
- [ ] User sending >5 messages in 5s gets flash error, message rejected
- [ ] Rate limit is per-user per-channel (not global)
- [ ] Test: `rate_limit_test.exs` verifies rejection after threshold

---

### 30A.2: Blocked users

**Schema:** `blocked_users` table
- `id` bigserial PK
- `blocker_id` references `users(id)` ON DELETE CASCADE
- `blocked_id` references `users(id)` ON DELETE CASCADE
- unique index on `[:blocker_id, :blocked_id]`
- timestamps

**Create:**
- `lib/chat_app/accounts/blocked_user.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_blocked_users.exs`

**Modify:**
- `lib/chat_app/accounts.ex` — `block_user/2`, `unblock_user/2`, `blocked?/2`, `list_blocked_users/1`
- `lib/chat_app_web/live/chat_live.html.heex` — hide messages from blocked users (client-side filter); "Block" option in user popover and context menu
- `lib/chat_app/direct_messages.ex` — prevent DM creation if blocked; prevent message send if blocked

**Done when:**
- [ ] User can block another user from profile popover
- [ ] Blocked user's messages are hidden in channels
- [ ] Blocked user cannot send DMs to blocker
- [ ] User can see and manage block list in settings

---

### 30A.3: DM consent / message requests

**Schema:** `dm_policy` string on `users` table (default `"everyone"`, values: `everyone` / `server_members` / `nobody`)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add `dm_policy` field
- `lib/chat_app/direct_messages.ex` — check policy before creating conversation; if `server_members`, verify shared server membership; if `nobody`, reject
- `lib/chat_app_web/live/dm_live.ex` — show policy rejection message when DM blocked
- `lib/chat_app_web/live/user_profile_live.ex` — DM policy selector in user settings
- `priv/repo/migrations/TIMESTAMP_add_dm_policy_to_users.exs`

**Done when:**
- [ ] User can set DM policy in settings (everyone/server members/nobody)
- [ ] DM creation respects policy
- [ ] Clear error message when DM blocked by policy

---

### 30A.4: Mention spam detection

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — in `handle_event("send_message", ...)`, count `@` mentions in message content; reject if >10 mentions per message; reject if >25 mentions across last 10 messages from same user
- `lib/chat_app/chat.ex` — `count_recent_mentions/2` helper query

**Done when:**
- [ ] Messages with >10 @mentions are rejected with error
- [ ] Rapid mention spam across messages triggers temporary block
- [ ] Admin/moderator bypass mention limits

---

## 30B: Moderation Tools

### 30B.5: User timeout/mute

**Schema:** `timeouts` table
- `id` bigserial PK
- `user_id` references `users(id)` ON DELETE CASCADE
- `server_id` references `servers(id)` ON DELETE CASCADE
- `moderator_id` references `users(id)`
- `reason` string
- `expires_at` utc_datetime NOT NULL
- unique index on `[:user_id, :server_id]` where `expires_at > now()`
- timestamps

**Create:**
- `lib/chat_app/chat/timeout.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_timeouts.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `timeout_user/4` (user, server, duration, reason), `remove_timeout/2`, `timed_out?/2`; duration options: 60s, 5m, 10m, 1h, 1d, 7d, 28d
- `lib/chat_app_web/live/chat_live.ex` — check `timed_out?/2` before sending messages; show timeout indicator + remaining time to timed-out user
- `lib/chat_app_web/live/chat_live.html.heex` — timeout button in member actions (duration picker dropdown); timeout indicator on timed-out users

**Done when:**
- [ ] Moderator can timeout user with duration and reason
- [ ] Timed-out user cannot send messages (read-only)
- [ ] Timeout expiry is automatic (checked via `expires_at`)
- [ ] User sees remaining timeout duration
- [ ] Moderator can remove timeout early

---

### 30B.6: AutoMod keyword/regex filtering

**Schema:** `automod_rules` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `name` string NOT NULL
- `type` string NOT NULL (`keyword` / `regex` / `mention_spam`)
- `pattern` string NOT NULL
- `action` string NOT NULL default `"block"` (`block` / `flag` / `timeout`)
- `enabled` boolean default true
- timestamps

**Create:**
- `lib/chat_app/chat/automod_rule.ex` — Ecto schema
- `lib/chat_app/chat/automod.ex` — `check_message/2` (message_content, server_id) returns `{:ok, :pass}` or `{:blocked, rule}` or `{:flagged, rule}`; compiles regex patterns, keyword matching (word boundary), built-in patterns (invites, mass mentions)
- `priv/repo/migrations/TIMESTAMP_create_automod_rules.exs`

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — call `Automod.check_message/2` before `create_message`; block or flag based on action
- `lib/chat_app_web/live/chat_live.html.heex` — AutoMod settings panel in server settings: rule CRUD, enable/disable toggle, test input field

**Done when:**
- [ ] Server admin can create keyword filter rules (block messages containing words)
- [ ] Server admin can create regex filter rules
- [ ] Blocked messages show error to sender, are not stored
- [ ] Flagged messages are stored but marked for moderator review
- [ ] Built-in rule: block Discord/competitor invite links (opt-in)
- [ ] Test input field lets admin verify rules before enabling

---

### 30B.7: Audit logging

**Schema:** `audit_logs` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `actor_id` references `users(id)`
- `action` string NOT NULL (e.g. `member_ban`, `member_kick`, `message_delete`, `role_update`, `channel_create`, `channel_delete`, `server_update`, `timeout_create`)
- `target_type` string (`user` / `message` / `channel` / `role` / `server`)
- `target_id` bigint
- `metadata` :map (JSON — action-specific details: reason, before/after values)
- timestamps (inserted_at only, no updated_at)

**Create:**
- `lib/chat_app/chat/audit_log.ex` — Ecto schema
- `lib/chat_app/chat/audit_logger.ex` — `log/4` (server_id, actor_id, action, opts) inserts audit entry; `list_audit_logs/2` with filters (action type, actor, date range)
- `priv/repo/migrations/TIMESTAMP_create_audit_logs.exs`

**Modify:**
- `lib/chat_app/chat.ex` — add `AuditLogger.log/4` calls to: `ban_user/3`, `kick_member/2`, `delete_message/2`, `update_role/2`, `create_channel/2`, `delete_channel/1`, `update_server/2`, `timeout_user/4`
- `lib/chat_app_web/live/chat_live.html.heex` — audit log viewer in server settings (filterable list, 50 entries per page)

**Done when:**
- [ ] All mod actions create audit log entries
- [ ] Audit log viewer shows action, actor, target, timestamp, and reason
- [ ] Filterable by action type and actor
- [ ] Audit logs are append-only (no edit/delete)

---

### 30B.8: User reporting system

**Schema:** `reports` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `reporter_id` references `users(id)`
- `reported_user_id` references `users(id)`
- `message_id` references `messages(id)` (nullable)
- `reason` string NOT NULL (`spam` / `harassment` / `hate_speech` / `nsfw` / `threats` / `other`)
- `description` text
- `status` string default `"pending"` (`pending` / `reviewed` / `actioned` / `dismissed`)
- `reviewer_id` references `users(id)` (nullable)
- `resolution_note` text
- timestamps

**Create:**
- `lib/chat_app/moderation/report.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_reports.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_report/2`, `list_reports/2` (server_id, filters), `resolve_report/3`
- `lib/chat_app_web/live/chat_live.html.heex` — "Report" button in message actions and user popover; report modal (reason picker + description); reports queue in server settings for moderators (pending count badge)

**Done when:**
- [ ] User can report a message or user with reason and description
- [ ] Moderators see reports queue with pending count
- [ ] Moderator can resolve: dismiss, action (ban/timeout), or escalate
- [ ] Reporter cannot see resolution details (privacy)

---

### 30B.9: Bulk message purge

**Modify:**
- `lib/chat_app/chat.ex` — `purge_messages/3` (channel_id, opts) where opts can be: `count: N` (last N messages), `user_id: id` (messages by user), `before: datetime`; deletes in batch, broadcasts removals
- `lib/chat_app_web/live/chat_live.ex` — handle_event for purge with confirmation modal
- `lib/chat_app_web/live/chat_live.html.heex` — purge button in channel settings (moderator only); options: last 10/50/100 messages, by user, time range

**Done when:**
- [ ] Moderator can purge last N messages from a channel
- [ ] Moderator can purge all messages by a specific user
- [ ] Purged messages disappear in real-time for all clients
- [ ] Purge action is audit-logged

---

## 30C: Account Security

### 30C.10: Two-factor authentication (2FA)

**Deps:** `{:nimble_totp, "~> 1.0"}` in `mix.exs`

**Schema:** Fields on `users` table
- `totp_secret` binary (encrypted)
- `totp_enabled` boolean default false
- `backup_codes` {:array, :string} (hashed)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add fields
- `lib/chat_app/accounts.ex` — `enable_totp/2` (generates secret, returns QR URI), `verify_totp/2`, `disable_totp/2`, `generate_backup_codes/1`, `verify_backup_code/2`
- `lib/chat_app_web/controllers/user_session_controller.ex` — after password/magic-link auth, if `totp_enabled`, redirect to 2FA challenge page instead of completing login
- `lib/chat_app_web/live/user_profile_live.ex` — 2FA setup flow: show QR code, verify code, save; show backup codes (once); disable 2FA
- `priv/repo/migrations/TIMESTAMP_add_totp_to_users.exs`

**Done when:**
- [ ] User can enable 2FA with authenticator app (QR code setup)
- [ ] Login requires TOTP code when 2FA is enabled
- [ ] Backup codes work as TOTP alternative
- [ ] User can disable 2FA (requires current TOTP code)

---

### 30C.11: NSFW channel gating

**Schema:** `nsfw` boolean on `channels` table (default false)

**Modify:**
- `lib/chat_app/chat/channel.ex` — add `nsfw` field
- `lib/chat_app_web/live/chat_live.ex` — on channel select, if `nsfw` and user hasn't confirmed, show age confirmation modal; store confirmation in session/assigns
- `lib/chat_app_web/live/chat_live.html.heex` — NSFW toggle in channel settings; NSFW badge on channel name in sidebar; age gate modal
- `priv/repo/migrations/TIMESTAMP_add_nsfw_to_channels.exs`

**Done when:**
- [ ] Admin can mark channel as NSFW
- [ ] NSFW channels show warning badge in sidebar
- [ ] First visit to NSFW channel shows age confirmation gate
- [ ] Confirmation persists for session (not re-asked per channel switch)

---

### 30C.12: Content scanning (uploads)

**Deps:** ClamAV daemon (clamdscan) or `{:ex_clam, "~> 0.1"}` in `mix.exs`

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — in upload `consume_uploaded_entries` callback, scan file binary with ClamAV before writing; reject infected files with error flash
- `lib/chat_app/content_scanner.ex` — `scan/1` (binary) → `{:ok, :clean}` or `{:error, :infected, threat_name}`; falls back to no-op if ClamAV unavailable

**Create:**
- `lib/chat_app/content_scanner.ex`

**Done when:**
- [ ] Uploaded files are scanned before storage
- [ ] Infected files are rejected with clear error message
- [ ] Scan failures are logged but don't block uploads (graceful degradation)

---

### 30C.13: Anti-raid mode

**Schema:** `anti_raid_enabled` boolean on `servers` (default false), `raid_mode_active` boolean (default false)

**Modify:**
- `lib/chat_app/chat.ex` — track join velocity per server (ETS counter, 10 joins in 60s triggers raid mode); when raid mode active: auto-kick new joins, require admin to deactivate; `toggle_anti_raid/2`, `check_raid/1`
- `lib/chat_app_web/live/chat_live.html.heex` — anti-raid toggle in server settings; raid mode alert banner for admins when active; manual deactivate button
- `priv/repo/migrations/TIMESTAMP_add_anti_raid_to_servers.exs`

**Done when:**
- [ ] Server admin can enable anti-raid mode
- [ ] Rapid joins (>10 in 60s) trigger automatic raid protection
- [ ] During raid mode, new joins are paused/kicked
- [ ] Admin sees alert and can manually deactivate

---

### 30C.14: COPPA age gate

**Schema:** `date_of_birth` :date on `users` (encrypted at rest)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add `date_of_birth` field (encrypted via Cloak or application-level encryption)
- `lib/chat_app_web/controllers/user_registration_controller.ex` — require DOB on registration; reject if under 13
- `priv/repo/migrations/TIMESTAMP_add_dob_to_users.exs`

**Done when:**
- [ ] Registration requires date of birth
- [ ] Users under 13 are rejected at registration
- [ ] DOB is encrypted at rest (not stored as plaintext)
- [ ] Existing users prompted to add DOB on next login
