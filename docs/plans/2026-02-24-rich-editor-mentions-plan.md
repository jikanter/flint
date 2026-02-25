# Rich Text Editor with @Mentions — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace the plain text message input with a TipTap rich text editor featuring markdown shortcuts and a floating @mention user selector with role-colored chips.

**Architecture:** TipTap editor runs inside a LiveView JS hook (`RichEditor`). Content serializes to markdown and syncs to a hidden input for standard `phx-submit`. The @mention extension provides a floating popup populated from the existing `@members` socket assign. Server-side rendering uses the existing `highlight_mentions/2` function enhanced with role colors.

**Tech Stack:** TipTap (ProseMirror), `@tiptap/starter-kit`, `@tiptap/extension-mention`, `@tiptap/extension-placeholder`, tippy.js, Phoenix LiveView hooks

---

## Task 1: Install TipTap npm dependencies

**Files:**
- Modify: `assets/js/app.js` (verify imports work after install)

**Step 1: Initialize npm in assets directory and install TipTap packages**

```bash
cd assets && npm init -y && npm install @tiptap/core @tiptap/pm @tiptap/starter-kit @tiptap/extension-mention @tiptap/extension-placeholder tippy.js
```

**Step 2: Verify esbuild can resolve the packages**

The esbuild config in `config/config.exs:50-55` already sets `NODE_PATH` to `deps` dir. npm packages install to `assets/node_modules/` and esbuild resolves them from the `cd: assets` working directory. Run:

```bash
mix assets.build
```

Expected: Build succeeds with no resolution errors.

**Step 3: Commit**

```bash
git add assets/package.json assets/package-lock.json
git commit -m "chore: add TipTap rich editor npm dependencies"
```

Note: Add `assets/node_modules/` to `.gitignore` if not already present.

---

## Task 2: Create the RichEditor JS hook (basic editor, no mentions yet)

**Files:**
- Create: `assets/js/rich-editor.js`
- Modify: `assets/js/app.js` (import and register hook)

**Step 1: Create the RichEditor hook module**

Create `assets/js/rich-editor.js`:

```javascript
import { Editor } from "@tiptap/core"
import StarterKit from "@tiptap/starter-kit"
import Placeholder from "@tiptap/extension-placeholder"

// Serialize TipTap editor content to markdown string
function toMarkdown(doc) {
  let out = ""
  doc.content.forEach((node, _offset, index) => {
    if (index > 0 && node.type.name !== "listItem") out += "\n"
    out += serializeNode(node)
  })
  return out.trim()
}

function serializeNode(node) {
  switch (node.type.name) {
    case "paragraph":
      return serializeInline(node) + "\n"
    case "codeBlock":
      return "```\n" + node.textContent + "\n```\n"
    case "blockquote":
      return node.content.content
        .map(child => "> " + serializeInline(child))
        .join("\n") + "\n"
    case "bulletList":
      return node.content.content
        .map(li => "- " + serializeInline(li.content.content[0]))
        .join("\n") + "\n"
    case "orderedList":
      return node.content.content
        .map((li, i) => `${i + 1}. ` + serializeInline(li.content.content[0]))
        .join("\n") + "\n"
    case "listItem":
      return serializeInline(node.content.content[0])
    default:
      return node.textContent
  }
}

function serializeInline(node) {
  if (!node.content) return ""
  let result = ""
  node.content.forEach(child => {
    let text = child.text || ""
    if (child.type.name === "mention") {
      result += `@${child.attrs.id}`
      return
    }
    if (child.marks) {
      child.marks.forEach(mark => {
        switch (mark.type.name) {
          case "bold": text = `**${text}**`; break
          case "italic": text = `*${text}*`; break
          case "strike": text = `~~${text}~~`; break
          case "code": text = "`" + text + "`"; break
        }
      })
    }
    result += text
  })
  return result
}

const RichEditor = {
  mounted() {
    const hiddenInput = this.el.querySelector("input[name='message[content]']")
    const editorContainer = this.el.querySelector("[data-rich-editor]")
    const placeholder = editorContainer.dataset.placeholder || "Message..."

    this.editor = new Editor({
      element: editorContainer,
      extensions: [
        StarterKit.configure({
          heading: false,
          horizontalRule: false,
          dropcursor: false,
          gapcursor: false,
        }),
        Placeholder.configure({ placeholder }),
      ],
      editorProps: {
        attributes: {
          class: "outline-none flex-1 py-3 text-flint-text min-h-[1.5rem] max-h-40 overflow-y-auto break-words",
        },
        handleKeyDown: (view, event) => {
          // Enter submits, Shift+Enter inserts newline
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault()
            const content = toMarkdown(view.state.doc)
            if (content.trim() === "") return true
            hiddenInput.value = content
            hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
            this.el.closest("form").requestSubmit()
            return true
          }
          return false
        },
      },
      onUpdate: ({ editor }) => {
        const content = toMarkdown(editor.state.doc)
        hiddenInput.value = content
        // Throttled typing indicator — dispatch keydown on the container
        this.pushEvent && this.el.dispatchEvent(
          new KeyboardEvent("keydown", { key: "typing", bubbles: true })
        )
      },
    })

    // Handle message_sent: clear editor
    this.handleEvent("message_sent", () => {
      this.editor.commands.clearContent()
      hiddenInput.value = ""
      hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
    })

    // Handle insert_emoji: insert at cursor
    this.handleEvent("insert_emoji", ({ emoji }) => {
      this.editor.commands.insertContent(emoji)
      this.editor.commands.focus()
    })
  },

  updated() {
    // Prevent LiveView DOM patches from clobbering the editor
  },

  destroyed() {
    if (this.editor) this.editor.destroy()
  },
}

export default RichEditor
```

**Step 2: Import and register hook in app.js**

In `assets/js/app.js`, add import and merge into hooks:

```javascript
// After existing imports
import RichEditor from "./rich-editor"

// Modify the hooks spread in LiveSocket constructor:
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, RichEditor},
})
```

**Step 3: Verify build succeeds**

```bash
mix assets.build
```

Expected: No errors.

**Step 4: Commit**

```bash
git add assets/js/rich-editor.js assets/js/app.js
git commit -m "feat: add RichEditor JS hook with TipTap integration"
```

---

## Task 3: Replace the plain input with the TipTap editor in the template

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex:1130-1162` (message form)
- Modify: `lib/chat_app_web/live/chat_live.html.heex:2129-2153` (remove old InsertEmoji hook — functionality now in RichEditor)

**Step 1: Replace the form markup**

Replace the form at lines 1130-1162 with:

```heex
<.form
  for={@message_form}
  id="message-form"
  phx-submit="send_message"
  phx-hook="RichEditor"
  class="flex items-center bg-flint-input rounded-lg px-4"
>
  <label class="cursor-pointer text-flint-muted hover:text-flint-text mr-2">
    <.live_file_input upload={@uploads.attachment} class="hidden" />
    <.icon name="hero-paper-clip" class="size-5" />
  </label>
  <div
    data-rich-editor
    data-placeholder={"Message ##{@channel.name}"}
    data-members={Jason.encode!(Enum.map(@members, fn m ->
      %{
        id: m.user.username || m.user.email,
        user_id: m.user_id,
        username: m.user.username || m.user.email,
        avatar_url: m.user.avatar_url,
        role_color: m.role && m.role.color || "#F5EDE6",
        online: MapSet.member?(@online_user_ids, m.user_id)
      }
    end))}
    class="flex-1"
  >
  </div>
  <input type="hidden" name="message[content]" value="" />
  <button
    type="button"
    phx-click="open_input_emoji_picker"
    class="text-flint-muted hover:text-flint-text ml-1 cursor-pointer"
    title="Insert emoji"
  >
    <.icon name="hero-face-smile" class="size-5" />
  </button>
  <button type="submit" class="text-flint-muted hover:text-flint-text ml-2">
    <.icon name="hero-paper-airplane" class="size-5" />
  </button>
</.form>
```

Key changes:
- `phx-hook` changed from `InsertEmoji` to `RichEditor`
- `.input` component replaced with `div[data-rich-editor]` (TipTap mounts here)
- Hidden `<input name="message[content]">` carries the serialized markdown
- `data-members` JSON attribute provides member data to the JS hook
- `data-placeholder` provides the channel-specific placeholder text

**Step 2: Remove the old InsertEmoji hook from the colocated script**

Delete lines 2124-2153 (the `InsertEmoji` export). The RichEditor hook now handles both `insert_emoji` and `message_sent` events.

**Step 3: Verify the app compiles and the editor renders**

```bash
source .envrc && mix phx.server
```

Visit `/chat`, select a server/channel, verify:
- TipTap editor renders in place of the old input
- Typing text works
- Enter submits the message
- Shift+Enter creates a newline
- Emoji picker inserts emoji into editor
- Editor clears after sending

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: replace plain text input with TipTap rich editor"
```

---

## Task 4: Add TipTap editor styles

**Files:**
- Modify: `assets/css/app.css`

**Step 1: Add editor styles to app.css**

Append these styles after the existing custom CSS:

```css
/* TipTap rich editor styles */
.tiptap {
  outline: none;
  word-break: break-word;
}

.tiptap p.is-editor-empty:first-child::before {
  content: attr(data-placeholder);
  float: left;
  color: var(--color-flint-muted);
  pointer-events: none;
  height: 0;
}

.tiptap p {
  margin: 0;
}

.tiptap strong {
  font-weight: 700;
  color: var(--color-flint-text);
}

.tiptap em {
  font-style: italic;
}

.tiptap del {
  text-decoration: line-through;
  color: var(--color-flint-muted);
}

.tiptap code {
  background: var(--color-flint-channel);
  color: var(--color-flint-ember);
  padding: 0.125rem 0.25rem;
  border-radius: 0.25rem;
  font-size: 0.875em;
  font-family: monospace;
}

.tiptap pre {
  background: var(--color-flint-server);
  border: 1px solid var(--color-flint-input);
  border-radius: 0.375rem;
  padding: 0.75rem;
  margin: 0.25rem 0;
  overflow-x: auto;
}

.tiptap pre code {
  background: none;
  color: var(--color-flint-text);
  padding: 0;
  border-radius: 0;
}

.tiptap blockquote {
  border-left: 3px solid var(--color-flint-ember);
  padding-left: 0.75rem;
  margin: 0.25rem 0;
  color: var(--color-flint-muted);
}

.tiptap ul {
  list-style: disc;
  padding-left: 1.5rem;
  margin: 0.125rem 0;
}

.tiptap ol {
  list-style: decimal;
  padding-left: 1.5rem;
  margin: 0.125rem 0;
}

/* Mention chips inside editor */
.tiptap .mention {
  display: inline-flex;
  align-items: center;
  gap: 0.125rem;
  border-radius: 0.25rem;
  padding: 0 0.25rem;
  font-weight: 500;
  font-size: 0.875em;
  white-space: nowrap;
  cursor: default;
}

/* Mention suggestion popup */
.mention-suggestion {
  background: var(--color-flint-server);
  border: 1px solid var(--color-flint-input);
  border-radius: 0.5rem;
  padding: 0.25rem;
  min-width: 12rem;
  max-height: 16rem;
  overflow-y: auto;
  box-shadow: 0 10px 25px rgba(0, 0, 0, 0.4);
}

.mention-suggestion-item {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.375rem 0.5rem;
  border-radius: 0.375rem;
  cursor: pointer;
  color: var(--color-flint-text);
}

.mention-suggestion-item:hover,
.mention-suggestion-item.is-selected {
  background: var(--color-flint-hover);
}

.mention-suggestion-item .avatar {
  width: 1.5rem;
  height: 1.5rem;
  border-radius: 9999px;
  background: var(--color-flint-ember);
  display: flex;
  align-items: center;
  justify-content: center;
  color: white;
  font-size: 0.625rem;
  font-weight: 700;
  flex-shrink: 0;
  overflow: hidden;
}

.mention-suggestion-item .avatar img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.mention-suggestion-item .online-dot {
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 9999px;
  flex-shrink: 0;
}

.mention-suggestion-item .online-dot.online {
  background: var(--color-flint-green);
}

.mention-suggestion-item .online-dot.offline {
  background: var(--color-flint-muted);
}
```

**Step 2: Verify editor styles render correctly**

Run `mix phx.server`, check that bold, italic, code, code blocks, blockquotes, and lists all render with Flint-themed styling inside the editor.

**Step 3: Commit**

```bash
git add assets/css/app.css
git commit -m "feat: add TipTap editor and mention popup styles"
```

---

## Task 5: Add @mention extension with floating popup

**Files:**
- Modify: `assets/js/rich-editor.js` (add Mention extension + suggestion renderer)

**Step 1: Add mention suggestion renderer and configure the Mention extension**

Update `assets/js/rich-editor.js` — add imports and the suggestion config:

```javascript
// Add to imports at top
import Mention from "@tiptap/extension-mention"
import tippy from "tippy.js"

// Add suggestion factory function before the RichEditor hook
function mentionSuggestion(members) {
  return {
    items: ({ query }) => {
      return members
        .filter(m => m.username.toLowerCase().includes(query.toLowerCase()))
        .slice(0, 8)
    },
    render: () => {
      let popup, component

      return {
        onStart: (props) => {
          component = document.createElement("div")
          component.classList.add("mention-suggestion")
          renderItems(component, props)

          popup = tippy("body", {
            getReferenceClientRect: props.clientRect,
            appendTo: () => document.body,
            content: component,
            showOnCreate: true,
            interactive: true,
            trigger: "manual",
            placement: "top-start",
          })[0]
        },

        onUpdate: (props) => {
          renderItems(component, props)
          popup.setProps({ getReferenceClientRect: props.clientRect })
        },

        onKeyDown: (props) => {
          if (props.event.key === "Escape") {
            popup.hide()
            return true
          }
          return handleKeyDown(component, props)
        },

        onExit: () => {
          if (popup) popup.destroy()
        },
      }
    },
  }
}

function renderItems(container, props) {
  container.innerHTML = ""
  props.items.forEach((item, index) => {
    const el = document.createElement("div")
    el.classList.add("mention-suggestion-item")
    if (index === (props.selectedIndex ?? 0)) el.classList.add("is-selected")

    const initial = (item.username || "?").charAt(0).toUpperCase()
    const avatarHtml = item.avatar_url
      ? `<img src="${item.avatar_url}" alt="" />`
      : initial

    el.innerHTML = `
      <div class="avatar">${avatarHtml}</div>
      <span style="color: ${item.role_color}">${item.username}</span>
      <span class="online-dot ${item.online ? 'online' : 'offline'}"></span>
    `
    el.addEventListener("click", () => props.command({ id: item.id, label: item.username }))
    container.appendChild(el)
  })
}

function handleKeyDown(container, props) {
  const items = container.querySelectorAll(".mention-suggestion-item")
  let selected = Array.from(items).findIndex(el => el.classList.contains("is-selected"))

  if (props.event.key === "ArrowDown") {
    selected = (selected + 1) % items.length
    items.forEach((el, i) => el.classList.toggle("is-selected", i === selected))
    return true
  }
  if (props.event.key === "ArrowUp") {
    selected = (selected - 1 + items.length) % items.length
    items.forEach((el, i) => el.classList.toggle("is-selected", i === selected))
    return true
  }
  if (props.event.key === "Enter") {
    props.items[selected] && props.command({ id: props.items[selected].id, label: props.items[selected].username })
    return true
  }
  return false
}
```

Then in the `mounted()` hook, parse the members data and add the Mention extension:

```javascript
mounted() {
  const hiddenInput = this.el.querySelector("input[name='message[content]']")
  const editorContainer = this.el.querySelector("[data-rich-editor]")
  const placeholder = editorContainer.dataset.placeholder || "Message..."
  const members = JSON.parse(editorContainer.dataset.members || "[]")

  this.editor = new Editor({
    // ... existing config ...
    extensions: [
      StarterKit.configure({ /* ... existing ... */ }),
      Placeholder.configure({ placeholder }),
      Mention.configure({
        HTMLAttributes: { class: "mention" },
        renderHTML: ({ node }) => {
          const member = members.find(m => m.id === node.attrs.id)
          const color = member?.role_color || "#F5EDE6"
          return [
            "span",
            {
              class: "mention",
              style: `background-color: ${color}20; color: ${color}`,
              "data-mention": node.attrs.id,
            },
            `@${node.attrs.label ?? node.attrs.id}`,
          ]
        },
        suggestion: mentionSuggestion(members),
      }),
    ],
    // ... rest of config ...
  })
}
```

**Step 2: Verify mention popup works**

Run `mix phx.server`, type `@` in the editor. Verify:
- Popup appears with member list
- Filtering works as you type after `@`
- Arrow keys navigate, Enter selects
- Selected mention appears as a colored chip
- Chip shows role color as background (20% opacity) and text color
- Backspace at chip boundary deletes entire chip
- Submitted message contains `@username` in markdown

**Step 3: Commit**

```bash
git add assets/js/rich-editor.js
git commit -m "feat: add @mention extension with floating suggestion popup"
```

---

## Task 6: Update highlight_mentions to use role colors in message display

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex:1730-1750` (`highlight_mentions/2`)

**Step 1: Update highlight_mentions to include role colors**

Replace the existing `highlight_mentions/2` function:

```elixir
def highlight_mentions(content, members \\ []) do
  member_map =
    members
    |> Enum.reduce(%{}, fn m, acc ->
      username = m.user.username || m.user.email
      color = if(m.role, do: m.role.color, else: "#F5EDE6")
      Map.put(acc, String.downcase(username), %{user_id: m.user.id, color: color})
    end)

  Regex.replace(~r/@(\w+)/, content, fn match, username ->
    escaped = match |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

    case Map.get(member_map, String.downcase(username)) do
      nil ->
        "<span class=\"rounded px-0.5\" style=\"background-color: #E8613C30; color: #E8613C\">#{escaped}</span>"

      %{user_id: user_id, color: color} ->
        "<a href=\"/profile/#{user_id}\" data-phx-link=\"redirect\" data-phx-link-state=\"push\" class=\"rounded px-0.5 hover:underline cursor-pointer\" style=\"background-color: #{color}20; color: #{color}\">#{escaped}</a>"
    end
  end)
  |> Phoenix.HTML.raw()
end
```

Key changes:
- Member map now stores `%{user_id, color}` instead of just user_id
- Mention spans use the member's role color for both background (20% opacity) and text
- Unmatched mentions use `flint-ember` color
- Removed the old `#dee0fc` Discord-era blue color

**Step 2: Verify rendered messages show role-colored mentions**

Send a message containing `@username`. Verify the mention renders with the correct role color in the message stream.

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex
git commit -m "feat: render @mentions with role colors in message display"
```

---

## Task 7: Update members data when membership changes

**Files:**
- Modify: `assets/js/rich-editor.js` (handle updated lifecycle)

**Step 1: Handle member list updates in the RichEditor hook**

When the LiveView re-renders (member joins/leaves/role changes), the `data-members` attribute updates. The hook should pick up the new data:

```javascript
updated() {
  const editorContainer = this.el.querySelector("[data-rich-editor]")
  const members = JSON.parse(editorContainer.dataset.members || "[]")
  // Update the mention extension's suggestion items source
  if (this.editor) {
    this._members = members
  }
}
```

Update `mentionSuggestion` to reference a mutable members ref so the popup always uses fresh data. Change it to accept a function:

```javascript
function mentionSuggestion(getMembers) {
  return {
    items: ({ query }) => {
      return getMembers()
        .filter(m => m.username.toLowerCase().includes(query.toLowerCase()))
        .slice(0, 8)
    },
    // ... rest stays the same
  }
}
```

In `mounted()`:
```javascript
this._members = members
// ...
Mention.configure({
  suggestion: mentionSuggestion(() => this._members),
})
```

**Step 2: Verify member updates propagate**

Have another user join the server while the editor is open. Verify typing `@` shows the new member.

**Step 3: Commit**

```bash
git add assets/js/rich-editor.js
git commit -m "feat: update mention suggestions when member list changes"
```

---

## Task 8: Final integration testing and cleanup

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (verify no stale InsertEmoji references)
- Verify: `lib/chat_app_web/live/chat_live.ex` (send_message handler needs no changes)

**Step 1: Verify full flow end-to-end**

Run `mix phx.server` and test:

1. Type a message with **bold**, *italic*, ~~strikethrough~~, `code`, and a code block — verify they render styled in the editor
2. Type `@` — verify popup appears with avatars, usernames, online dots, role colors
3. Select a mention — verify chip appears with role-colored styling
4. Press backspace at chip — verify entire chip deletes
5. Press Enter — verify message sends, editor clears
6. View sent message — verify markdown renders correctly with role-colored mention spans
7. Press Shift+Enter — verify newline inserts
8. Use emoji picker — verify emoji inserts at cursor
9. Upload attachment with message — verify both send together
10. Edit a message — verify existing edit form still works (it uses its own input, not TipTap)

**Step 2: Check for any remaining InsertEmoji references**

Search for `InsertEmoji` in the codebase. If the old colocated hook export was removed in Task 3, there should be no references. If the DM live view (`dm_live.html.heex`) also uses InsertEmoji, leave it untouched for now (separate scope).

**Step 3: Run tests**

```bash
source .envrc && mix test
```

Expected: All existing tests pass. The `send_message` handler hasn't changed — it still reads `message[content]` from form params.

**Step 4: Final commit**

```bash
git add -A
git commit -m "feat: complete rich text editor with @mentions integration"
```
