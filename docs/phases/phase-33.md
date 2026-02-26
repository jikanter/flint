# Phase 33: Engagement Layer

**Goal:** Transform Flint from a chat tool into a community hangout.

**Dependencies:** Phase 32A (Oban for async jobs, S3 for media storage)

---

## 33A: Expression & Interaction

### 33A.1: GIF picker (Tenor API)

**Deps:** Tenor API key (env var `TENOR_API_KEY`)

**Create:**
- `lib/chat_app/tenor.ex` — `search/2` (query, limit) → list of GIF URLs; `trending/1` (limit) → list; caches results in ETS (5min TTL)
- `assets/js/gif-picker.js` — JS hook: search input, grid of GIF thumbnails, click to insert

**Modify:**
- `lib/chat_app_web/live/chat_live.ex` — `handle_event("send_gif", %{"url" => url})` creates message with GIF embed
- `lib/chat_app_web/live/chat_live.html.heex` — GIF button next to emoji picker; GIF picker popover (search + trending grid)
- `lib/chat_app/chat/message.ex` — add `embed_type` field (nullable — `gif` / `poll` / etc.) or use metadata map

**Done when:**
- [ ] GIF button opens picker with search and trending
- [ ] Selecting a GIF sends it as a message
- [ ] GIFs render inline (not as raw URLs)
- [ ] Search is debounced and results cached

---

### 33A.2: Polls

**Schema:** `polls` table + `poll_votes` table
- `polls`: `id`, `message_id` references `messages`, `question` string, `options` {:array, :string}, `multiple_choice` boolean default false, `expires_at` utc_datetime (nullable), timestamps
- `poll_votes`: `id`, `poll_id` references `polls`, `user_id` references `users`, `option_index` integer, unique index on `[:poll_id, :user_id, :option_index]`, timestamps

**Create:**
- `lib/chat_app/chat/poll.ex` — Ecto schema
- `lib/chat_app/chat/poll_vote.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_polls.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_poll/2`, `vote_poll/3`, `poll_results/1`
- `lib/chat_app_web/live/chat_live.html.heex` — poll creation form (triggered by `/poll` command or button); poll display: question, option bars with vote counts and percentages, vote button per option; real-time updates via PubSub
- `lib/chat_app_web/live/chat_live.ex` — handle poll events

**Done when:**
- [ ] User can create a poll with question and 2-10 options
- [ ] Users can vote (single or multiple choice)
- [ ] Results display as horizontal bar chart with percentages
- [ ] Votes update in real-time
- [ ] Optional expiration time

---

### 33A.3: Custom status (text + emoji)

**Schema:** Fields on `users` table
- `status_text` string (max 128 chars, nullable)
- `status_emoji` string (nullable)
- `status_expires_at` utc_datetime (nullable)

**Modify:**
- `lib/chat_app/accounts/user.ex` — add fields
- `lib/chat_app_web/live/chat_live.html.heex` — status display next to username in member list and popover; status editor in user settings area (text input + emoji picker + duration selector: 30m, 1h, 4h, today, custom, don't clear)
- `lib/chat_app_web/presence.ex` — include `status_text` and `status_emoji` in Presence meta
- `priv/repo/migrations/TIMESTAMP_add_status_to_users.exs`

**Done when:**
- [ ] User can set custom status text and emoji
- [ ] Status visible in member list and profile popover
- [ ] Status can auto-expire after chosen duration
- [ ] "Clear status" button works

---

### 33A.4: Display names / server nicknames

**Schema:** `nickname` string on `memberships` table

**Modify:**
- `lib/chat_app/chat/membership.ex` — add `nickname` field (max 32 chars)
- `lib/chat_app/chat.ex` — `set_nickname/3` (user, server, nickname)
- `lib/chat_app_web/live/chat_live.html.heex` — display `nickname || username` in messages and member list; "Change Nickname" in user self-menu; admin can set nicknames for other members
- `priv/repo/migrations/TIMESTAMP_add_nickname_to_memberships.exs`

**Done when:**
- [ ] User can set per-server nickname
- [ ] Nickname displays instead of username in that server
- [ ] Admin can change other members' nicknames
- [ ] Username still visible in profile popover

---

## 33B: Community Tools

### 33B.5: Welcome screen / server guide

**Schema:** `welcome_config` jsonb on `servers` table (nullable)
- Structure: `%{description: string, channels: [%{id, description}], enabled: boolean}`

**Modify:**
- `lib/chat_app/chat/server.ex` — add `welcome_config` field
- `lib/chat_app_web/live/chat_live.html.heex` — welcome modal on first visit to a server (for new members): server description, recommended channels with descriptions, "Get Started" button; welcome config editor in server settings
- `priv/repo/migrations/TIMESTAMP_add_welcome_config_to_servers.exs`

**Done when:**
- [ ] Server admin can configure welcome screen (description + featured channels)
- [ ] New members see welcome screen on first visit
- [ ] Welcome screen shows once per user per server
- [ ] Featured channels are clickable

---

### 33B.6: Rules screening / membership gating

**Schema:** `rules_text` text on `servers` (nullable), `rules_accepted` boolean on `memberships` (default false)

**Modify:**
- `lib/chat_app/chat/server.ex` — add `rules_text` field
- `lib/chat_app/chat/membership.ex` — add `rules_accepted` field
- `lib/chat_app_web/live/invite_live.ex` — if server has rules, show rules acceptance screen before completing join
- `lib/chat_app_web/live/chat_live.html.heex` — rules editor in server settings; if rules not accepted, show rules gate instead of chat
- `priv/repo/migrations/TIMESTAMP_add_rules_to_servers_and_memberships.exs`

**Done when:**
- [ ] Server admin can set server rules text
- [ ] New members must accept rules before accessing server
- [ ] Rules are shown during invite join flow
- [ ] Members who haven't accepted see rules gate

---

### 33B.7: Forum channels

**Schema:** `channel_type` extended to include `forum`; `forum_posts` table
- `forum_posts`: `id`, `channel_id` references `channels`, `author_id` references `users`, `title` string, `pinned` boolean default false, `locked` boolean default false, `tags` {:array, :string}, timestamps
- Forum post replies use existing `messages` table with `forum_post_id` FK

**Create:**
- `lib/chat_app/chat/forum_post.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_forum_posts.exs`

**Modify:**
- `lib/chat_app/chat/channel.ex` — extend type enum to include `forum`
- `lib/chat_app/chat.ex` — `create_forum_post/2`, `list_forum_posts/2` (sorted by latest reply), `lock_post/1`, `pin_post/1`
- `lib/chat_app_web/live/chat_live.html.heex` — forum channel view: post list (title, author, reply count, last activity, tags); post detail view with threaded replies; create post form (title + body); tag filter

**Done when:**
- [ ] Admin can create forum-type channels
- [ ] Users can create posts with title and body
- [ ] Posts display as sortable list (latest activity, most replies)
- [ ] Each post has its own reply thread
- [ ] Posts can be pinned, locked, and tagged

---

### 33B.8: Scheduled events with RSVP

**Schema:** `events` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `channel_id` references `channels(id)` (nullable — event location)
- `creator_id` references `users(id)`
- `name` string NOT NULL
- `description` text
- `start_time` utc_datetime NOT NULL
- `end_time` utc_datetime
- `image_url` string
- timestamps

**Schema:** `event_rsvps` table
- `id`, `event_id` references `events`, `user_id` references `users`, `status` string (`interested` / `going`), unique index on `[:event_id, :user_id]`, timestamps

**Create:**
- `lib/chat_app/chat/event.ex` — Ecto schema
- `lib/chat_app/chat/event_rsvp.ex` — Ecto schema
- `lib/chat_app/workers/event_reminder_worker.ex` — Oban scheduled job: notify RSVPed users 15min before start
- `priv/repo/migrations/TIMESTAMP_create_events.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_event/2`, `rsvp_event/3`, `list_upcoming_events/1`
- `lib/chat_app_web/live/chat_live.html.heex` — events panel in server: upcoming events list, event detail (name, time, description, RSVP counts, attendees), create event form; event card in channel header when event is happening in that channel

**Done when:**
- [ ] Admin can create events with name, time, description, and channel
- [ ] Users can RSVP (Interested / Going)
- [ ] Upcoming events visible in server
- [ ] Reminder notification 15min before start
- [ ] Event count and next event shown in server sidebar

---

### 33B.9: Group DMs

**Modify:**
- `lib/chat_app/direct_messages.ex` — extend `create_conversation/2` to accept list of user_ids (2-10); `add_member/2`, `remove_member/2`; group name and icon support
- `lib/chat_app/direct_messages/conversation.ex` — add `name` string (nullable), `icon_url` string (nullable), `is_group` boolean
- `lib/chat_app_web/live/dm_live.ex` — group DM creation (multi-select users); group name editor; member list sidebar; add/remove members
- `priv/repo/migrations/TIMESTAMP_add_group_dm_fields.exs`

**Done when:**
- [ ] User can create group DM with 2-10 users
- [ ] Group DM has editable name and icon
- [ ] Members can be added/removed
- [ ] Messages broadcast to all group members
- [ ] Group DMs appear in DM sidebar with group icon

---

### 33B.10: Community onboarding (role/channel selection)

**Schema:** `onboarding_config` jsonb on `servers` (nullable)
- Structure: `%{roles: [%{id, label, emoji}], channels: [%{id, label, emoji}], enabled: boolean}`

**Modify:**
- `lib/chat_app/chat/server.ex` — add `onboarding_config` field
- `lib/chat_app_web/live/chat_live.html.heex` — after welcome screen (33B.5), show role/channel selection: checkboxes with labels and emoji for self-assignable roles and optional channel subscriptions
- `lib/chat_app/chat.ex` — `apply_onboarding/3` assigns selected roles, subscribes to selected channels
- `priv/repo/migrations/TIMESTAMP_add_onboarding_config_to_servers.exs`

**Done when:**
- [ ] Server admin can configure onboarding roles and channels
- [ ] New members see role/channel selection after welcome screen
- [ ] Selected roles are auto-assigned
- [ ] Onboarding only shows once per user per server

---

## 33C: Branding & Expression

### 33C.11: Server banner / description

**Schema:** Fields on `servers` table
- `banner_url` string (nullable)
- `description` text (max 500 chars, nullable)

**Modify:**
- `lib/chat_app/chat/server.ex` — add fields
- `lib/chat_app_web/live/chat_live.html.heex` — banner display at top of channel list (collapsible); description in server info popover; banner upload + description editor in server settings
- `priv/repo/migrations/TIMESTAMP_add_banner_to_servers.exs`

**Done when:**
- [ ] Server admin can upload banner image and set description
- [ ] Banner displays at top of channel sidebar
- [ ] Description visible in server info area
- [ ] Banner upload uses S3 storage (Phase 32A.3)

---

### 33C.12: Profile badges

**Schema:** `badges` {:array, :string} on `users` table

**Modify:**
- `lib/chat_app/accounts/user.ex` — add `badges` field
- `lib/chat_app_web/live/chat_live.html.heex` — badge icons in profile popover and member list (Pro subscriber, server booster, early supporter, bot developer)
- `lib/chat_app/accounts.ex` — `award_badge/2`, `revoke_badge/2`; auto-award on relevant events (Pro subscription → "pro" badge, etc.)
- `priv/repo/migrations/TIMESTAMP_add_badges_to_users.exs`

**Done when:**
- [ ] Badges display in profile popover and member list
- [ ] Pro badge auto-awarded on subscription
- [ ] Early supporter badge for pre-launch users
- [ ] Badges are additive (multiple badges possible)

---

### 33C.13: Stage channels

**Schema:** Extend `channel_type` to include `stage`

**Modify:**
- `lib/chat_app/chat/channel.ex` — add `stage` to type enum
- `lib/chat_app/voice/room.ex` — stage mode: speakers list (initially just channel creator), audience list; `request_to_speak/2`, `invite_to_speak/2`, `move_to_audience/2`
- `lib/chat_app_web/live/chat_live.html.heex` — stage UI: speakers section (large tiles), audience section (small avatars), hand raise button for audience, speaker controls for moderators

**Done when:**
- [ ] Admin can create stage-type channels
- [ ] Stage has speakers and audience sections
- [ ] Audience members can request to speak (raise hand)
- [ ] Moderator can invite to speak or move back to audience
- [ ] Only speakers' audio is broadcast

---

### 33C.14: Stickers

**Schema:** `sticker_packs` table + `stickers` table
- `sticker_packs`: `id`, `server_id` references `servers` (nullable — null = platform stickers), `name` string, `description` text, timestamps
- `stickers`: `id`, `pack_id` references `sticker_packs`, `name` string, `image_url` string, timestamps

**Create:**
- `lib/chat_app/chat/sticker_pack.ex` — Ecto schema
- `lib/chat_app/chat/sticker.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_stickers.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_sticker_pack/2`, `add_sticker/2`, `list_sticker_packs/1`
- `lib/chat_app_web/live/chat_live.html.heex` — sticker picker (tab in emoji picker area); sticker display in messages (larger than emoji, image-based); sticker pack management in server settings

**Done when:**
- [ ] Server admin can create sticker packs and upload stickers
- [ ] Users can send stickers in messages
- [ ] Stickers render as large inline images
- [ ] Sticker picker shows available packs

---

### 33C.15: Soundboard

**Schema:** `soundboard_sounds` table
- `id`, `server_id` references `servers`, `name` string, `audio_url` string, `uploaded_by_id` references `users`, `volume` float default 1.0, timestamps

**Create:**
- `lib/chat_app/chat/soundboard_sound.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_soundboard_sounds.exs`

**Modify:**
- `lib/chat_app/chat.ex` — `create_soundboard_sound/2`, `list_soundboard_sounds/1`, `delete_soundboard_sound/1`
- `lib/chat_app_web/live/chat_live.html.heex` — soundboard panel in voice channel view: grid of sound buttons; sound management in server settings (upload, rename, delete, volume)
- VoiceChat JS hook — play soundboard audio: fetch audio, decode, inject into voice channel's audio output

**Done when:**
- [ ] Admin can upload sound clips to server soundboard
- [ ] Users in voice channel see soundboard button grid
- [ ] Playing a sound broadcasts to all voice channel participants
- [ ] Individual volume control per sound

---

### 33C.16: Announcement channels

**Schema:** Extend `channel_type` to include `announcement`; `channel_follows` table
- `channel_follows`: `id`, `source_channel_id` references `channels`, `target_channel_id` references `channels`, `target_server_id` references `servers`, timestamps

**Create:**
- `lib/chat_app/chat/channel_follow.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_channel_follows.exs`

**Modify:**
- `lib/chat_app/chat/channel.ex` — add `announcement` to type enum
- `lib/chat_app/chat.ex` — on message create in announcement channel, auto-publish to following channels; `follow_channel/2`, `unfollow_channel/2`
- `lib/chat_app_web/live/chat_live.html.heex` — "Follow" button on announcement channels; followed channels show source server name on cross-posted messages

**Done when:**
- [ ] Admin can create announcement-type channels
- [ ] Other servers can follow announcement channels
- [ ] Messages in announcement channels auto-publish to followers
- [ ] Cross-posted messages show source attribution

---

### 33C.17: Connected accounts

**Schema:** `connected_accounts` table
- `id`, `user_id` references `users`, `provider` string (`github` / `spotify` / `twitter` / `twitch`), `provider_id` string, `display_name` string, `profile_url` string, timestamps; unique index on `[:user_id, :provider]`

**Create:**
- `lib/chat_app/accounts/connected_account.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_connected_accounts.exs`

**Modify:**
- `lib/chat_app/accounts.ex` — `connect_account/2`, `disconnect_account/2`, `list_connected_accounts/1`
- `lib/chat_app_web/live/user_profile_live.ex` — connected accounts section in profile settings; OAuth flow for each provider
- `lib/chat_app_web/live/chat_live.html.heex` — connected accounts display in profile popover (icons + links)

**Done when:**
- [ ] User can connect GitHub, Spotify, Twitter, Twitch accounts
- [ ] Connected accounts display in profile popover
- [ ] User can disconnect accounts
- [ ] OAuth flow handles provider auth

---

### 33C.18: Avatar decorations

**Schema:** `avatar_decorations` table
- `id`, `name` string, `image_url` string, `price_cents` integer, `category` string, timestamps
- `user_avatar_decoration_id` references `avatar_decorations` on `users` table

**Create:**
- `lib/chat_app/accounts/avatar_decoration.ex` — Ecto schema
- `priv/repo/migrations/TIMESTAMP_create_avatar_decorations.exs`

**Modify:**
- `lib/chat_app/accounts/user.ex` — add `avatar_decoration_id` FK
- `lib/chat_app_web/live/chat_live.html.heex` — render decoration overlay on avatar (CSS positioned border/frame/animation); decoration picker in profile settings
- `lib/chat_app/billing.ex` — decoration purchase flow (one-time Stripe payment)

**Done when:**
- [ ] User can browse and purchase avatar decorations
- [ ] Purchased decorations appear as overlay on avatar everywhere
- [ ] Decoration visible to other users in chat and member list
- [ ] Purchase uses Stripe one-time payment

---

### 33C.19: Digital goods shop

**Create:**
- `lib/chat_app_web/live/shop_live.ex` — shop page: browse avatar decorations, profile effects, sticker packs; categories, preview, purchase button

**Modify:**
- `lib/chat_app_web/router.ex` — add `/shop` route
- `lib/chat_app/billing.ex` — `purchase_item/3` (user, item_type, item_id) → Stripe one-time payment

**Done when:**
- [ ] `/shop` page shows purchasable cosmetics
- [ ] Users can preview items before purchase
- [ ] Purchase flow uses Stripe
- [ ] Purchased items appear in user's inventory
