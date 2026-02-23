# Bug Fixes + Phase 28 Foundation Polish — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Fix critical bugs (B1-B8) and implement Phase 28 Foundation Polish to transform perceived quality with high-impact, low-effort changes.

**Architecture:** All changes are in the existing Phoenix LiveView app. Bug fixes are text/config changes. Phase 28 items modify templates (`.heex`), CSS (`app.css`), LiveView modules (`.ex`), and JS hooks. No new schemas or migrations needed.

**Tech Stack:** Phoenix 1.8, LiveView, Tailwind CSS 4, HEEx templates, colocated JS hooks

**Important:** Run `source .envrc` before any `mix` commands. The linter auto-formats files — always re-read before editing.

---

## Bug Fixes (B1-B8)

### Task 1: B1 — Fix "Welcome to ChatApp" branding

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:1304`

**Step 1: Fix the text**

Change line 1304 from:
```heex
<p class="text-2xl mb-2 text-flint-text font-semibold">Welcome to ChatApp</p>
```
to:
```heex
<p class="text-2xl mb-2 text-flint-text font-semibold font-display">Welcome to Flint</p>
```

Note: `font-display` adds Instrument Serif per brand guidelines for empty states.

**Step 2: Verify in browser**

Run: `source .envrc && mix phx.server`
Navigate to `/chat` with no server selected. Confirm "Welcome to Flint" in Instrument Serif.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "fix: rename 'Welcome to ChatApp' to 'Welcome to Flint'"
```

---

### Task 2: B2 — Fix email sender branding

**Files:**
- Modify: `lib/chat_app/accounts/user_notifier.ex:12`

**Step 1: Fix the sender**

Change line 12 from:
```elixir
|> from({"ChatApp", "contact@example.com"})
```
to:
```elixir
|> from({"Flint", "noreply@flint.chat"})
```

**Step 2: Search for any other "ChatApp" references in user-facing code**

Run: `grep -r "ChatApp" lib/ --include="*.heex" --include="*.ex" -l`

Check each result — module names like `ChatApp` and `ChatAppWeb` are internal and should NOT be renamed. Only rename user-visible strings (email sender, page text, etc.).

**Step 3: Commit**

```bash
git add lib/chat_app/accounts/user_notifier.ex
git commit -m "fix: update email sender from 'ChatApp' to 'Flint'"
```

---

### Task 3: B4 — Fix ROADMAP Phase 24 status

**Files:**
- Modify: `docs/ROADMAP.md:231`

**Step 1: Update Phase 24 status**

Change the Phase 24 header and checkboxes to reflect partial implementation. The header should read:

```markdown
### Phase 24: Voice & Video Upgrades [IN PROGRESS]

Replacing P2P WebRTC mesh with server-side SFU using ex_webrtc. ~15% complete (IceConfig + Peer GenServer on `phase-24-voice-video-upgrades` branch).

- [x] SFU integration (ex_webrtc) — dependency added, Peer GenServer started
- [x] TURN server (Rel, Elixir TURN) — IceConfig module with env-based config
- [ ] Room/RoomSupervisor GenServer tree
- [ ] VoiceChat hook rewrite (P2P → SFU)
- [ ] Noise suppression (RNNoise via WASM)
- [ ] Screen sharing (WebRTC getDisplayMedia)
- [ ] Camera video streams
- [ ] Video grid layout (CSS Grid)
- [ ] Bandwidth-adaptive quality (simulcast)
- [ ] Voice quality indicator (RTT/ping display)
- [ ] VAD sensitivity slider
- [ ] ICE restart & reconnection
- [ ] Per-channel bitrate configuration
```

**Step 2: Commit**

```bash
git add docs/ROADMAP.md
git commit -m "fix: correct Phase 24 status from DONE to IN PROGRESS"
```

---

### Task 4: B5 — Fix flint-muted contrast ratio

**Files:**
- Modify: `assets/css/app.css:99`

**Step 1: Update the color**

Change line 99 from:
```css
--color-flint-muted: #8A7E76;
```
to:
```css
--color-flint-muted: #A09890;
```

This raises contrast from ~3.5:1 to ~4.6:1 against `#2A2422` (flint-chat), passing WCAG AA. The warm undertone is preserved.

**Step 2: Visually verify**

Check timestamps, placeholder text, "Online" labels, and channel descriptions in the browser. Confirm text is more readable but still feels secondary/muted.

**Step 3: Commit**

```bash
git add assets/css/app.css
git commit -m "fix: lighten flint-muted to pass WCAG AA contrast (4.6:1)"
```

---

### Task 5: B6 — Fix double navigation flash

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex:237-246`

**Step 1: Understand the problem**

When navigating to `/chat/servers/:id` (no channel), `load_server_auto_channel/3` at line 237 does `push_navigate` to the first text channel. This causes a double `handle_params` invocation: first for the server-only URL, then for the server+channel URL. Two topbar flashes occur.

**Step 2: Fix by replacing push_navigate with a direct load**

Replace the `load_server_auto_channel` function (lines 237-274) with:

```elixir
defp load_server_auto_channel(socket, user, server_id) do
  server = Chat.get_server!(server_id)
  membership = Chat.get_membership(user.id, server.id)

  if membership do
    channels = Chat.list_channels(server.id)
    first_text = Enum.find(channels, fn c -> c.type == "text" end)

    if first_text do
      # Load the channel directly instead of push_navigate to avoid double navigation
      load_server_and_channel(socket, user, server_id, first_text.id)
    else
      members = Chat.list_members(server.id)
      roles = Chat.list_roles(server.id)
      custom_emojis = Chat.list_custom_emojis(server.id)

      socket
      |> assign(:server, server)
      |> assign(:channels, channels)
      |> assign(:channel, nil)
      |> assign(:members, members)
      |> assign(:membership, membership)
      |> assign(:roles, roles)
      |> assign(:bans, [])
      |> assign(:custom_emojis, custom_emojis)
      |> assign(:voice_channel, nil)
      |> assign(:voice_users, %{})
    end
  else
    socket
    |> put_flash(:error, "You are not a member of this server.")
    |> push_navigate(to: ~p"/chat")
  end
end
```

**Step 3: Verify**

Navigate to `/chat/servers/:id` — should load the first channel directly with a single topbar flash, no redirect.

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex
git commit -m "fix: eliminate double navigation when loading server without channel"
```

---

### Task 6: B7 — Fix DM ScrollBottom inconsistency

**Files:**
- Modify: `lib/chat_app_web/live/dm_live.html.heex:428-442`

**Step 1: Replace the simple DM ScrollBottom with the smart version from ChatLive**

Replace lines 428-442 in `dm_live.html.heex`:

```javascript
export const ScrollBottom = {
  mounted() {
    this.el.scrollTop = this.el.scrollHeight;
    this._prevScrollHeight = this.el.scrollHeight;
    this.observer = new MutationObserver(() => {
      const el = this.el;
      const oldScrollHeight = this._prevScrollHeight;
      const newScrollHeight = el.scrollHeight;
      const wasNearBottom = (el.scrollTop + el.clientHeight) >= (oldScrollHeight - 50);
      if (wasNearBottom) {
        el.scrollTop = newScrollHeight;
      } else {
        el.scrollTop += (newScrollHeight - oldScrollHeight);
      }
      this._prevScrollHeight = newScrollHeight;
    });
    this.observer.observe(this.el, { childList: true, subtree: true });
  },
  updated() {
    this.el.scrollTop = this.el.scrollHeight;
    this._prevScrollHeight = this.el.scrollHeight;
  },
  destroyed() {
    if (this.observer) this.observer.disconnect();
  }
};
```

**Step 2: Verify**

Open a DM conversation with many messages. Scroll up to read history. New messages from the other user should NOT yank scroll to bottom while reading history.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/dm_live.html.heex
git commit -m "fix: DM scroll preserves position when reading history"
```

---

### Task 7: B8 — Fix role colors to Flint brand palette

**Files:**
- Modify: `lib/chat_app/chat.ex:51,60,69`

**Step 1: Update default role colors**

The current colors are Discord-era:
- Owner: `#f47fff` (pink/purple)
- Admin: `#5865f2` (Discord blurple)
- Member: `#dcddde` (Discord gray)

Replace with Flint brand-aligned colors:

Line 51 — owner color:
```elixir
color: "#E8613C",
```

Line 60 — admin color:
```elixir
color: "#D4A574",
```

Line 69 — member color:
```elixir
color: "#F5EDE6",
```

Rationale: Owner gets ember orange (the brand accent). Admin gets a warm amber/tan. Member gets the standard warm-white text color so their names blend naturally.

**Step 2: Note on existing servers**

This only affects newly created servers. Existing servers retain their current role colors (stored in the DB). To update existing servers, a migration or manual update would be needed, but that is out of scope here.

**Step 3: Commit**

```bash
git add lib/chat_app/chat.ex
git commit -m "fix: update default role colors to Flint brand palette"
```

---

### Task 8: B3 — Verify IdleDetect hook cleanup (no-op if already fixed)

**Files:**
- Read: `lib/chat_app_web/live/chat_live.html.heex:2286-2337`

**Step 1: Verify the hook**

Read the `IdleDetect` hook's `destroyed()` method. The explore agent found it **does** properly remove listeners at lines 2330-2337. Verify this by reading the code.

If listeners ARE properly cleaned up (they store references in `this._handlers` and `this._visChange` and remove them in `destroyed()`), mark B3 as a false positive and skip.

If listeners are NOT cleaned up, add proper cleanup in `destroyed()`.

**Step 2: Commit (only if changes were made)**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "fix: ensure IdleDetect hook cleans up event listeners"
```

---

## Phase 28: Foundation Polish

### Task 9: 28.1 — Modal animations (show transitions)

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (multiple locations)
- Reference: `lib/chat_app_web/components/core_components.ex:451-470` for `show/1` and `hide/1`

**Step 1: Add hidden + opacity-0 default to modal backdrops**

Each modal wrapper (the fixed backdrop `div`) needs `hidden` class so `JS.show` can animate it. Add `class="hidden"` to each modal if not already present. The modals:

| Modal ID | Approx Line | Current Visibility |
|----------|-------------|-------------------|
| `#create-server-modal` | 1324 | Conditionally rendered (OK) |
| `#create-channel-modal` | 1364 | Conditionally rendered (OK) |
| `#server-settings-modal` | 1411 | Conditionally rendered (OK) |
| `#search-modal` | 1721 | `:if=` conditional (OK) |
| `#pins-modal` | 1822 | `:if=` conditional (OK) |
| `#emoji-picker-backdrop` | 1676 | `:if=` conditional (OK) |

For conditionally rendered modals (`:if=`), animations must be handled via CSS transitions on mount since they are added/removed from the DOM. For `JS.show/JS.hide` modals, replace raw calls with animated versions.

**Step 2: Replace JS.show/JS.hide calls with animated versions**

For every `JS.show(to: "#create-server-modal")`, replace with:
```elixir
show("#create-server-modal")
```

For every `JS.hide(to: "#create-server-modal")`, replace with:
```elixir
hide("#create-server-modal")
```

This uses the `CoreComponents.show/1` and `hide/1` which have 300ms/200ms transitions built in.

Import needed at top of template or use full module path. Since `CoreComponents` is already imported in `ChatLive`, `show/1` and `hide/1` should be available.

Locations to update:
- Line 55: `phx-click={JS.show(to: "#create-server-modal")}` → `phx-click={show("#create-server-modal")}`
- Line 71: `phx-click={JS.show(to: "#server-settings-modal") |> JS.push("open_settings")}` → `phx-click={show("#server-settings-modal") |> JS.push("open_settings")}`
- Line 89: `phx-click={JS.show(to: "#create-channel-modal")}` → `phx-click={show("#create-channel-modal")}`
- Line 210: same as 89
- Line 1292: same as 89
- Line 1309: same as 55
- Line 1327/1331: `phx-click-away={JS.hide(to: "#create-server-modal")}` → `phx-click-away={hide("#create-server-modal")}`
- Line 1346: cancel button `phx-click={JS.hide(to: "#create-server-modal")}` → `phx-click={hide("#create-server-modal")}`
- Line 1367/1371: same pattern for create-channel-modal
- Line 1393: cancel button for create-channel-modal
- Line 1417/1422: server-settings-modal show/hide

Also add `class="hidden"` to the outermost div of each modal that uses `JS.show/JS.hide` (not the `:if=` conditional ones).

**Step 3: Verify**

Open and close each modal. Confirm smooth 300ms fade-in / 200ms fade-out with scale animation.

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add open/close animations to all modals"
```

---

### Task 10: 28.2 — Message appear/delete animations

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:566` (message container div)
- Modify: `assets/css/app.css` (add phx-remove animation)

**Step 1: Add CSS for message removal animation**

Add to `app.css` after the existing animation definitions (after line ~205):

```css
/* Message removal animation */
.phx-remove-start {
  opacity: 1;
  max-height: 200px;
  transition: opacity 150ms ease-out, max-height 150ms ease-out;
}
.phx-remove-end {
  opacity: 0;
  max-height: 0;
  overflow: hidden;
}
```

**Step 2: Add appear animation to message container**

On the message stream item div (line ~566), add a mounted transition:

```heex
<div
  id={"message-#{message.id}"}
  phx-mounted={JS.transition({"opacity-0 translate-y-1", "opacity-100 translate-y-0"}, time: 150)}
  class="group relative flex items-start gap-3 px-4 py-1 hover:bg-flint-hover/30"
  ...
>
```

**Step 3: Verify**

Send a message — should fade up into view. Delete a message — should fade out and collapse.

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex assets/css/app.css
git commit -m "feat: add message appear and delete animations"
```

---

### Task 11: 28.3 — Message action button transitions

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:614`

**Step 1: Replace instant show/hide with opacity transition**

Change line 614 from:
```heex
<div class="ml-auto hidden group-hover:flex group-focus-within:flex items-center gap-1">
```
to:
```heex
<div class="ml-auto flex opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 transition-opacity duration-100 pointer-events-none group-hover:pointer-events-auto group-focus-within:pointer-events-auto items-center gap-1">
```

**Step 2: Verify**

Hover over a message — action buttons should fade in over 100ms instead of popping.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: smooth fade transition for message action buttons"
```

---

### Task 12: 28.4 — Button loading/disabled states

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (multiple submit buttons)

**Step 1: Add `phx-disable-with` to form submit buttons**

Key buttons to update:
- Create server submit button (~line 1341): add `phx-disable-with="Creating..."`
- Create channel submit button (~line 1389): add `phx-disable-with="Creating..."`
- Send message submit (the input itself, ~line 952): no change needed (form clears naturally)
- Transfer ownership button (~line 1486): add `phx-disable-with="Transferring..."`
- Delete server button (~line 1584): add `phx-disable-with="Deleting..."`

**Step 2: Verify**

Click "Create Server" — button should show "Creating..." and be disabled until the response returns.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add loading states to form submit buttons"
```

---

### Task 13: 28.5 — Autofocus on modal inputs

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (modal input fields)

**Step 1: Add autofocus to modal inputs**

For each modal's first input field, add the `autofocus` attribute:

- Create server modal — server name input (~line 1337): add `autofocus`
- Create channel modal — channel name input (~line 1380): add `autofocus`
- Search modal — search input (~line 1743): add `autofocus`

Note: Since these are shown/hidden with JS (not conditionally rendered), `autofocus` alone may not work. Use `phx-mounted` isn't available since they're not re-mounted. Instead, chain `JS.focus()` onto the show call:

Update the show calls from Task 9:
```elixir
phx-click={show("#create-server-modal") |> JS.focus(to: "#create-server-modal input[name='server[name]']")}
```

Or simpler: add an `id` to each input and chain `JS.focus(to: "#server-name-input")` onto each modal show command.

**Step 2: Verify**

Click "Create Server" button — the server name input should be focused immediately.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: autofocus first input when modals open"
```

---

### Task 14: 28.6 — Copy invite link button

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:428-433` (channel header invite display)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:1453-1460` (server settings invite section)

**Step 1: Add a CopyToClipboard JS hook**

Add a new colocated hook in `chat_live.html.heex` (in the `<script>` section):

```javascript
export const CopyToClipboard = {
  mounted() {
    this.el.addEventListener("click", () => {
      const text = this.el.dataset.copyText;
      if (text && navigator.clipboard) {
        navigator.clipboard.writeText(text).then(() => {
          const original = this.el.textContent;
          this.el.textContent = "Copied!";
          setTimeout(() => { this.el.textContent = original; }, 2000);
        });
      }
    });
  }
};
```

**Step 2: Add copy button next to invite code in channel header**

Find the invite code display in the channel header (~line 428-433). Add a copy button:

```heex
<button
  id="copy-invite-header"
  phx-hook="CopyToClipboard"
  data-copy-text={url(~p"/invite/#{@server.invite_code}")}
  class="text-xs text-flint-muted hover:text-flint-ember transition-colors cursor-pointer"
  title="Copy invite link"
>
  <.icon name="hero-clipboard-document" class="size-4 inline" /> Copy
</button>
```

**Step 3: Add copy button in server settings invite section**

Find the invite section in server settings (~line 1453-1460). Add similar copy button near the invite code display.

**Step 4: Verify**

Click "Copy" — clipboard should contain the full invite URL. Button text should briefly change to "Copied!".

**Step 5: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add copy-to-clipboard for invite links"
```

---

### Task 15: 28.7 — Emoji picker in message input

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (message input area ~line 942)
- Modify: `lib/chat_app_web/live/chat_live.ex` (add insert-emoji event handler)

**Step 1: Add emoji button to message input**

In the message input form (around line 942-957), add an emoji button after the attachment icon:

```heex
<button
  type="button"
  phx-click="open_input_emoji_picker"
  class="text-flint-muted hover:text-flint-text transition-colors ml-1"
  title="Insert emoji"
>
  <.icon name="hero-face-smile" class="size-5" />
</button>
```

**Step 2: Add event handler in chat_live.ex**

Add a new event handler that opens the emoji picker in "insert" mode (vs "react" mode):

```elixir
def handle_event("open_input_emoji_picker", _, socket) do
  {:noreply, assign(socket, emoji_picker_message_id: :input)}
end
```

**Step 3: Update emoji picker to handle :input mode**

In the emoji picker template section (~line 1673), update the `toggle_reaction` click handler to check if `@emoji_picker_message_id == :input`. If so, instead of toggling a reaction, push an event to insert the emoji into the message input.

Add a new event handler:
```elixir
def handle_event("toggle_reaction", %{"emoji" => emoji}, %{assigns: %{emoji_picker_message_id: :input}} = socket) do
  {:noreply,
   socket
   |> push_event("insert_emoji", %{emoji: emoji})
   |> assign(:emoji_picker_message_id, nil)}
end
```

**Step 4: Add JS hook to insert emoji at cursor**

Add to the existing hooks or create a new `InsertEmoji` hook on the message input that listens for the `insert_emoji` push_event and appends the emoji text to the input value.

**Step 5: Verify**

Click the smiley face, select an emoji, verify it appears in the message input text.

**Step 6: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex lib/chat_app_web/live/chat_live.ex
git commit -m "feat: add emoji picker accessible from message input"
```

---

### Task 16: 28.8 — Skeleton loading screens

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex:149` (load_server_and_channel)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (add skeleton template)

**Step 1: Add a `:loading` assign**

In `handle_params` (line 84), before calling load functions, set `assign(:loading, true)`. After loading completes, set `assign(:loading, false)`.

Better approach: use async loading. In `handle_params`, assign skeleton state immediately, then send self a message to load data:

```elixir
# In handle_params, when server_id and channel_id are present:
socket =
  socket
  |> assign(:loading, true)
  |> assign(:server, server)  # assign server name for header
  |> assign(:channel, channel) # assign channel name for header

send(self(), {:load_channel_data, server_id, channel_id})
{:noreply, socket}
```

Then handle the data load in `handle_info`:

```elixir
def handle_info({:load_channel_data, server_id, channel_id}, socket) do
  # ... existing load logic from load_server_and_channel ...
  {:noreply, assign(socket, :loading, false)}
end
```

**Step 2: Add skeleton template**

In the message area of `chat_live.html.heex`, add a skeleton block:

```heex
<%= if @loading do %>
  <div class="flex-1 overflow-y-auto p-4 space-y-4">
    <%= for i <- 1..6 do %>
      <div class="flex items-start gap-3">
        <div class="skeleton w-10 h-10 rounded-full shrink-0"></div>
        <div class="flex-1 space-y-2">
          <div class="flex gap-2">
            <div class={"skeleton h-4 rounded #{if rem(i, 2) == 0, do: "w-24", else: "w-32"}"}></div>
            <div class="skeleton h-3 w-16 rounded"></div>
          </div>
          <div class={"skeleton h-4 rounded #{if rem(i, 3) == 0, do: "w-3/4", else: "w-1/2"}"}></div>
        </div>
      </div>
    <% end %>
  </div>
<% end %>
```

**Step 3: Verify**

Switch between channels — should see skeleton shimmer briefly before messages load.

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add skeleton loading screens for channel transitions"
```

---

### Task 17: 28.9 — Custom confirmation modals

**Files:**
- Modify: `lib/chat_app_web/components/core_components.ex` (add confirm_modal component)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (replace data-confirm usages)
- Modify: `lib/chat_app_web/live/chat_live.ex` (add confirmation event handlers)

**Step 1: Add a `<.confirm_modal>` function component to CoreComponents**

```elixir
attr :id, :string, required: true
attr :title, :string, required: true
attr :message, :string, required: true
attr :confirm_text, :string, default: "Confirm"
attr :cancel_text, :string, default: "Cancel"
attr :confirm_event, :string, required: true
attr :confirm_value, :map, default: %{}
attr :danger, :boolean, default: false

def confirm_modal(assigns) do
  ~H"""
  <div id={@id} class="hidden fixed inset-0 z-50 flex items-center justify-center bg-black/60">
    <div class="bg-flint-channel rounded-lg shadow-xl w-full max-w-md mx-4 p-6">
      <h3 class="font-display text-lg font-bold text-flint-text mb-2">{@title}</h3>
      <p class="text-flint-muted text-sm mb-6">{@message}</p>
      <div class="flex justify-end gap-3">
        <button
          type="button"
          phx-click={hide("##{@id}")}
          class="px-4 py-2 text-sm text-flint-muted hover:text-flint-text transition-colors"
        >
          {@cancel_text}
        </button>
        <button
          type="button"
          phx-click={hide("##{@id}") |> JS.push(@confirm_event, value: @confirm_value)}
          class={"px-4 py-2 text-sm rounded-lg text-white #{if @danger, do: "bg-red-500 hover:bg-red-600", else: "bg-flint-ember hover:brightness-110"} transition-colors"}
        >
          {@confirm_text}
        </button>
      </div>
    </div>
  </div>
  """
end
```

**Step 2: Replace data-confirm usages one at a time**

This is a large refactor. Replace each `data-confirm` with a two-step flow:
1. Button click → `show("#confirm-delete-message")` (opens the modal)
2. Modal confirm → pushes the actual event

Start with message deletion (line 681) as the pattern, then apply to all 10 instances.

Example for delete message — replace:
```heex
<button phx-click="delete_message" phx-value-id={message.id} data-confirm="Delete this message?">
```
with:
```heex
<button phx-click={show("#confirm-delete-#{message.id}")}>
```
and add the modal:
```heex
<.confirm_modal
  id={"confirm-delete-#{message.id}"}
  title="Delete Message"
  message="Are you sure you want to delete this message? This cannot be undone."
  confirm_text="Delete"
  confirm_event="delete_message"
  confirm_value={%{id: message.id}}
  danger={true}
/>
```

**Note:** For messages inside a stream, placing a modal per-message is expensive. A better approach is a single shared confirmation modal with dynamic content, updated via assigns when the trigger button is clicked. This reduces DOM nodes significantly. Consider adding `@confirm_action` and `@confirm_params` assigns that are set when any confirmation-requiring button is clicked.

**Step 3: Verify**

Delete a message — should see a Flint-styled modal instead of the browser's native dialog.

**Step 4: Commit**

```bash
git add lib/chat_app_web/components/core_components.ex lib/chat_app_web/live/chat_live.html.heex lib/chat_app_web/live/chat_live.ex
git commit -m "feat: replace browser confirm dialogs with Flint-styled modals"
```

---

### Task 18: 28.10 — Lazy loading for images

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (attachment images, avatar images)
- Modify: `lib/chat_app_web/live/dm_live.html.heex` (same)

**Step 1: Add `loading="lazy"` to attachment images**

Find the message attachment `<img>` tag (search for `attachment_url` and `image?`). Add `loading="lazy"` to each image attachment display.

In `chat_live.html.heex` (~line 763):
```heex
<img src={message.attachment_url} alt={message.attachment_filename} loading="lazy" class="max-w-full md:max-w-md max-h-80 rounded" />
```

Do the same in `dm_live.html.heex` for DM attachment images.

**Step 2: Add `loading="lazy"` to avatars in the member list**

The member list sidebar renders avatar images for each member. Add `loading="lazy"` to those avatar `<img>` tags (but NOT to the first few visible avatars in the message stream to avoid layout shift).

**Step 3: Verify**

Open browser DevTools Network tab. Scroll down in a channel with many images — images should only load as they approach the viewport.

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex lib/chat_app_web/live/dm_live.html.heex
git commit -m "feat: add lazy loading to attachment and avatar images"
```

---

## Final Task: Update ROADMAP

### Task 19: Add Phase 28 to ROADMAP and mark complete items

**Files:**
- Modify: `docs/ROADMAP.md`

**Step 1: Add Phase 28 section after Phase 26**

```markdown
### Phase 28: Foundation Polish [DONE]

High-impact, low-effort UX improvements.

- [x] Modal open/close animations (300ms fade+scale via CoreComponents show/hide)
- [x] Message appear/delete animations (150ms fade-up, fade-out+collapse)
- [x] Message action button smooth transitions (opacity fade instead of instant show/hide)
- [x] Button loading/disabled states (phx-disable-with on all form submits)
- [x] Autofocus on modal inputs
- [x] Copy invite link button (clipboard API + "Copied!" feedback)
- [x] Emoji picker accessible from message input
- [x] Skeleton loading screens for channel transitions
- [x] Custom Flint-styled confirmation modals (replace 10 browser data-confirm dialogs)
- [x] Lazy loading for attachment and avatar images
```

Mark items as checked only as they are completed.

**Step 2: Move relevant backlog items to completed**

Move "Rename all instances of ChatApp" from Backlog to the bug fixes if completed.

**Step 3: Commit**

```bash
git add docs/ROADMAP.md
git commit -m "docs: add Phase 28 Foundation Polish to roadmap"
```

---

## Summary

| Task | Description | Effort |
|------|-------------|--------|
| 1 | B1: Fix "Welcome to ChatApp" → "Welcome to Flint" | 5 min |
| 2 | B2: Fix email sender branding | 5 min |
| 3 | B4: Fix ROADMAP Phase 24 status | 5 min |
| 4 | B5: Fix flint-muted contrast | 15 min |
| 5 | B6: Fix double navigation flash | 30 min |
| 6 | B7: Fix DM scroll inconsistency | 15 min |
| 7 | B8: Fix role colors to Flint palette | 10 min |
| 8 | B3: Verify IdleDetect cleanup (likely no-op) | 5 min |
| 9 | 28.1: Modal animations | 45 min |
| 10 | 28.2: Message appear/delete animations | 30 min |
| 11 | 28.3: Message action button transitions | 10 min |
| 12 | 28.4: Button loading states | 20 min |
| 13 | 28.5: Autofocus on modal inputs | 20 min |
| 14 | 28.6: Copy invite link button | 30 min |
| 15 | 28.7: Emoji picker in message input | 45 min |
| 16 | 28.8: Skeleton loading screens | 60 min |
| 17 | 28.9: Custom confirmation modals | 90 min |
| 18 | 28.10: Lazy loading for images | 15 min |
| 19 | Update ROADMAP | 10 min |

**Total estimated time:** ~7-8 hours of focused work
