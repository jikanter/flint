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
