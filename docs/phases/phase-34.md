# Phase 34: Developer Platform

**Goal:** Build external developer surface area.

**Dependencies:** Phase 30 (rate limiting), Phase 32A (Oban for webhook delivery)

---

## 34A: REST API Foundation

### 34A.1: API token authentication

**Schema:** `api_tokens` table
- `id` bigserial PK
- `user_id` references `users(id)` ON DELETE CASCADE
- `token_hash` string NOT NULL (hashed, never store raw)
- `name` string NOT NULL
- `scopes` {:array, :string} default `["read"]` (values: `read`, `write`, `admin`)
- `last_used_at` utc_datetime
- `revoked_at` utc_datetime
- timestamps

**Create:**
- `lib/chat_app/accounts/api_token.ex` — Ecto schema; `generate_token/0` returns `{raw_token, hashed_token}`
- `lib/chat_app_web/plugs/api_auth.ex` — Plug: extract Bearer token from Authorization header, lookup by hash, verify not revoked, assign `current_user` + `current_token`
- `priv/repo/migrations/TIMESTAMP_create_api_tokens.exs`

**Modify:**
- `lib/chat_app/accounts.ex` — `create_api_token/2`, `list_api_tokens/1`, `revoke_api_token/1`
- `lib/chat_app_web/router.ex` — add `pipeline :api` with `ApiAuth` plug; scope `/api/v1` through it
- User settings: token management page (create, list, revoke)

**Done when:**
- [ ] User can create named API token with chosen scopes
- [ ] Token authenticates via `Authorization: Bearer <token>`
- [ ] Revoked tokens are rejected
- [ ] `last_used_at` updated on each request
- [ ] Raw token shown only once on creation

---

### 34A.2: API rate limiting

**Create:**
- `lib/chat_app_web/plugs/api_rate_limit.ex` — Plug using Hammer: 50 req/s per token (global), 10 req/s for write endpoints; sets response headers: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`; returns 429 with `Retry-After` on exceed

**Modify:**
- `lib/chat_app_web/router.ex` — add `ApiRateLimit` to API pipeline

**Done when:**
- [ ] Rate limit headers present on all API responses
- [ ] 429 returned when limit exceeded
- [ ] `Retry-After` header set on 429
- [ ] Different limits for read vs write

---

### 34A.3: REST API v1 — Read endpoints

**Create:**
- `lib/chat_app_web/controllers/api/v1/server_controller.ex` — `index` (user's servers), `show`
- `lib/chat_app_web/controllers/api/v1/channel_controller.ex` — `index` (server's channels)
- `lib/chat_app_web/controllers/api/v1/message_controller.ex` — `index` (channel messages, cursor-paginated)
- `lib/chat_app_web/controllers/api/v1/member_controller.ex` — `index` (server members)
- `lib/chat_app_web/controllers/api/v1/user_controller.ex` — `me` (current user)
- JSON views for each controller

**Modify:**
- `lib/chat_app_web/router.ex` — routes under `scope "/api/v1"`

**Done when:**
- [ ] `GET /api/v1/servers` returns user's servers as JSON
- [ ] `GET /api/v1/servers/:id/channels` returns channels
- [ ] `GET /api/v1/channels/:id/messages?limit=50&before=ID` returns paginated messages
- [ ] `GET /api/v1/servers/:id/members` returns members with roles
- [ ] `GET /api/v1/users/me` returns authenticated user
- [ ] All endpoints respect user's permissions (only accessible servers/channels)

---

### 34A.4: REST API v1 — Write endpoints

**Modify:**
- `lib/chat_app_web/controllers/api/v1/message_controller.ex` — `create` (send message), `update` (edit), `delete`
- `lib/chat_app_web/controllers/api/v1/channel_controller.ex` — `create`
- `lib/chat_app_web/controllers/api/v1/member_controller.ex` — `update` (assign role)
- All write actions use existing `Chat` context functions → PubSub broadcast (messages sent via API appear in real-time for LiveView users)

**Done when:**
- [ ] `POST /api/v1/channels/:id/messages` sends message (appears in real-time)
- [ ] `PATCH /api/v1/messages/:id` edits message
- [ ] `DELETE /api/v1/messages/:id` deletes message
- [ ] Write endpoints require `write` scope on token
- [ ] Permission checks match LiveView behavior

---

## 34B: Bot Infrastructure

### 34B.5: Bot accounts

**Schema:** Fields on `users`: `bot` boolean default false, `bot_owner_id` references `users(id)`

**Modify:**
- `lib/chat_app/accounts/user.ex` — add fields
- `lib/chat_app/accounts.ex` — `create_bot/2` (owner, attrs) creates user with `bot: true`, no password/email verification
- `lib/chat_app_web/live/chat_live.html.heex` — `[BOT]` badge next to bot usernames in member list and messages
- Developer settings: bot creation/management UI
- `priv/repo/migrations/TIMESTAMP_add_bot_fields_to_users.exs`

**Done when:**
- [ ] Developer can create a bot account from developer settings
- [ ] Bot has `[BOT]` badge in UI
- [ ] Bot can authenticate with API token
- [ ] Bot can join servers via invite or owner action
- [ ] Bot cannot log in via web UI

---

### 34B.6: Outgoing webhooks

**Schema:** `webhooks` table
- `id` bigserial PK
- `server_id` references `servers(id)` ON DELETE CASCADE
- `channel_id` references `channels(id)` (nullable — null = all channels)
- `url` string NOT NULL
- `secret` string NOT NULL (for HMAC signature)
- `events` {:array, :string} NOT NULL (values: `message_created`, `message_updated`, `message_deleted`, `member_joined`, `member_left`)
- `active` boolean default true
- timestamps

**Create:**
- `lib/chat_app/chat/webhook.ex` — Ecto schema
- `lib/chat_app/webhooks.ex` — `dispatch/3` (server_id, event, payload): finds matching webhooks, enqueues delivery jobs; `sign/2` (payload, secret) → HMAC-SHA256 hex signature
- `lib/chat_app/workers/webhook_worker.ex` — Oban worker: POST JSON to URL with `X-Flint-Signature` header; retry 3x with exponential backoff
- `priv/repo/migrations/TIMESTAMP_create_webhooks.exs`

**Modify:**
- `lib/chat_app/chat.ex` — after message create/update/delete and member join/leave, call `Webhooks.dispatch/3`
- `lib/chat_app_web/live/chat_live.html.heex` — webhook management in server settings (CRUD, event selection, test button)

**Done when:**
- [ ] Server admin can create webhooks with URL, events, and channel filter
- [ ] Events trigger HTTP POST to webhook URL
- [ ] Payload signed with HMAC-SHA256
- [ ] Failed deliveries retry 3 times
- [ ] Test button sends sample payload

---

### 34B.7: OAuth2 provider

**Schema:** `oauth_applications`, `oauth_grants`, `oauth_access_tokens` tables
- `oauth_applications`: `id`, `client_id` string (unique), `client_secret_hash` string, `name` string, `redirect_uris` {:array, :string}, `owner_id` references `users`, timestamps
- `oauth_grants`: `id`, `code` string (unique), `application_id` FK, `user_id` FK, `scopes` {:array, :string}, `redirect_uri` string, `expires_at` utc_datetime, `revoked_at` utc_datetime, timestamps
- `oauth_access_tokens`: `id`, `token_hash` string, `application_id` FK, `user_id` FK, `scopes` {:array, :string}, `expires_at` utc_datetime, `revoked_at` utc_datetime, timestamps

**Create:**
- Ecto schemas for all three
- `lib/chat_app_web/controllers/oauth_controller.ex` — `GET /oauth/authorize` (consent screen), `POST /oauth/authorize` (grant), `POST /oauth/token` (exchange code for token)
- `lib/chat_app_web/live/oauth/authorize_live.ex` — consent screen: app name, requested scopes, approve/deny
- `priv/repo/migrations/TIMESTAMP_create_oauth_tables.exs`

**Done when:**
- [ ] Developer can register OAuth application in developer portal
- [ ] Authorization code flow: redirect → consent → code → token exchange
- [ ] Access tokens authenticate API requests (same as API tokens)
- [ ] Tokens are scoped and expiring
- [ ] User can revoke application access

---

## 34C: Real-time & Interactions

### 34C.8: WebSocket Gateway

**Create:**
- `lib/chat_app_web/channels/gateway_socket.ex` — Phoenix Socket: authenticate via bot token in connect params
- `lib/chat_app_web/channels/gateway_channel.ex` — Phoenix Channel at `"gateway:*"`: on join, subscribe to user's servers' PubSub topics; broadcast events: `message_create`, `message_update`, `message_delete`, `presence_update`, `typing_start`, `voice_state_update`; heartbeat every 30s

**Modify:**
- `lib/chat_app_web/endpoint.ex` — mount gateway socket at `/gateway`
- `lib/chat_app/chat.ex` — ensure PubSub broadcasts include enough data for Gateway consumers

**Done when:**
- [ ] Bot connects via WebSocket at `/gateway` with token
- [ ] Bot receives real-time events for servers it's a member of
- [ ] Heartbeat keeps connection alive
- [ ] Disconnect on invalid/revoked token

---

### 34C.9: Slash commands

**Schema:** `slash_commands` table
- `id`, `application_id` references `oauth_applications`, `name` string, `description` string, `options` jsonb, `server_id` references `servers` (nullable — null = global), timestamps; unique index on `[:application_id, :name, :server_id]`

**Create:**
- `lib/chat_app/chat/slash_command.ex`
- `priv/repo/migrations/TIMESTAMP_create_slash_commands.exs`

**Modify:**
- `lib/chat_app_web/controllers/api/v1/command_controller.ex` — `create`, `update`, `delete` for command registration
- `assets/js/rich-editor.js` — detect `/` prefix in editor, show command autocomplete dropdown
- `lib/chat_app_web/live/chat_live.ex` — on command submit, POST to application's interaction URL; render response (ephemeral or channel message)

**Done when:**
- [ ] Developer can register slash commands via API
- [ ] Typing `/` in message input shows command autocomplete
- [ ] Selecting command sends interaction to app's URL
- [ ] App response renders in chat (ephemeral or visible to all)

---

### 34C.10: Message components

**Schema:** `components` jsonb field on `messages` table

**Modify:**
- `lib/chat_app/chat/message.ex` — add `components` field
- `lib/chat_app_web/live/chat_live.html.heex` — render components below message content: button rows, select menus; on click, POST interaction to app URL; update message with response
- `priv/repo/migrations/TIMESTAMP_add_components_to_messages.exs`

**Done when:**
- [ ] Messages can contain button rows and select menus
- [ ] Clicking a button sends interaction to app
- [ ] App can update the message in response
- [ ] Ephemeral responses visible only to the clicker

---

### 34C.11: Gateway intents system

**Modify:**
- `lib/chat_app_web/channels/gateway_channel.ex` — accept `intents` param on join (bitmask); filter events by intent category: `MESSAGES` (message_create/update/delete), `PRESENCE` (presence_update), `MEMBERS` (member_joined/left), `VOICE` (voice_state_update)
- Bot token schema: `default_intents` field

**Done when:**
- [ ] Bot can specify intents on Gateway connect
- [ ] Only subscribed event categories are delivered
- [ ] Default intents = all (backwards-compatible)

---

### 34C.12: Bot voice connections

**Modify:**
- `lib/chat_app/voice/room.ex` — accept bot peers (not tied to LiveView PID); bot joins via Gateway event
- `lib/chat_app_web/channels/gateway_channel.ex` — handle `voice_state_update` events for bot join/leave/mute

**Done when:**
- [ ] Bot can join voice channel via Gateway
- [ ] Bot can receive audio streams
- [ ] Bot can send audio (music bot use case)
- [ ] Bot voice state visible to other participants

---

## 34D: Developer Experience

### 34D.13: Developer portal

**Create:**
- `lib/chat_app_web/live/developer_live.ex` — application management: create/edit/delete apps, view client_id/secret, configure redirect URIs, manage webhooks, register slash commands, view usage stats

**Modify:**
- `lib/chat_app_web/router.ex` — add `/developer` routes
- User settings: link to developer portal

**Done when:**
- [ ] Developer can create and manage applications
- [ ] Client credentials visible (secret shown once)
- [ ] Can configure OAuth redirect URIs
- [ ] Can view API usage statistics

---

### 34D.14: API documentation / OpenAPI

**Create:**
- `docs/api/openapi.yaml` — OpenAPI 3.1 spec for all v1 endpoints
- `lib/chat_app_web/live/docs_live.ex` — interactive API docs page (render from OpenAPI spec or static)

**Modify:**
- `lib/chat_app_web/router.ex` — add `/developers` route for docs

**Done when:**
- [ ] OpenAPI spec covers all v1 endpoints
- [ ] `/developers` serves interactive documentation
- [ ] Getting started guide included
- [ ] Authentication guide included

---

### 34D.15: App directory / marketplace

**Schema:** `app_listings` table
- `id`, `application_id` references `oauth_applications`, `description` text, `category` string, `icon_url` string, `install_count` integer default 0, `approved` boolean default false, timestamps

**Create:**
- `lib/chat_app/accounts/app_listing.ex`
- `lib/chat_app_web/live/app_directory_live.ex` — browse apps by category, search, "Add to Server"
- `priv/repo/migrations/TIMESTAMP_create_app_listings.exs`

**Done when:**
- [ ] Developer can submit app to directory
- [ ] Users can browse and search apps
- [ ] "Add to Server" installs the app (bot joins server)
- [ ] Install count tracked

---

### 34D.16: Rich Presence / Activity SDK

**Modify:**
- `lib/chat_app_web/presence.ex` — add `activity` field to Presence meta: `%{type: "playing"/"listening"/"watching", name: string, details: string}`
- `lib/chat_app_web/channels/gateway_channel.ex` — accept `set_activity` event from bots
- `lib/chat_app_web/live/chat_live.html.heex` — display activity under username in member list and popover ("Playing Minecraft", "Listening to Spotify")

**Done when:**
- [ ] Bots can set activity status for users via Gateway
- [ ] Activity displays in member list and profile popover
- [ ] Activity clears when bot disconnects

---

### 34D.17: SDK / client libraries

**Create:**
- Separate repos for JS/TS and Python client libraries
- Auto-generated from OpenAPI spec using `openapi-generator`

**Done when:**
- [ ] `npm install @flint/api` works
- [ ] `pip install flint-api` works
- [ ] Libraries cover all v1 endpoints
- [ ] README with quickstart examples
