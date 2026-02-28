# Phase 29: Rich Text Editor & @Mentions

*Generated with Showboat CLI*

Phase 29 replaced the plain text message input with a TipTap (ProseMirror) rich text editor featuring markdown shortcuts and a floating @mention user selector with role-colored mention chips. Messages are stored as markdown strings on the server with no schema changes. The RichEditor JS hook manages the editor lifecycle, serialization to markdown, and the @mention suggestion popup. The Markdown module renders @mentions with role-colored styling in the message display.

## Key Features

- **TipTap Editor**: ProseMirror-based rich text with StarterKit (bold, italic, strikethrough, code, lists, blockquotes, code blocks)
- **Markdown Shortcuts**: `**bold**`, `*italic*`, `~~strike~~`, `` `code` ``, ``` ```block``` ```, `> quote`, `- list`, `1. list`
- **@Mention System**: Floating suggestion popup with member avatars, usernames, online status, role colors
- **Role-Colored Chips**: Mentions render with the member's role color (background 20% opacity, text color)
- **Message Storage**: Still markdown strings, no database schema changes
- **NPM Dependencies**: @tiptap/core, @tiptap/pm, @tiptap/starter-kit, @tiptap/extension-mention, @tiptap/extension-placeholder, tippy.js
- **JS Hook**: RichEditor hook handles editor creation, markdown serialization, emoji insertion, and message clearing
- **Server-Side Rendering**: Markdown module highlights @mentions with role colors

## TipTap NPM Packages

```bash
grep '"@tiptap' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/package.json
```

```output
    "@tiptap/core": "^3.20.0",
    "@tiptap/extension-mention": "^3.20.0",
    "@tiptap/extension-placeholder": "^3.20.0",
    "@tiptap/pm": "^3.20.0",
    "@tiptap/starter-kit": "^3.20.0",
```

## Tippy.js Dependency

```bash
grep 'tippy' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/package.json
```

```output
    "tippy.js": "^6.3.7"
```

## RichEditor JS Hook File Exists

```bash
ls -lh /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js | head -1
```

```output
-rw-r--r--  1 admin  staff  18K Feb 26 10:49 /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js
```

## RichEditor Hook Imports TipTap

```bash
grep -E 'import.*from.*@tiptap|import.*tippy' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js | head -10
```

```output
import { Editor } from "@tiptap/core"
import StarterKit from "@tiptap/starter-kit"
import Placeholder from "@tiptap/extension-placeholder"
import Mention from "@tiptap/extension-mention"
import tippy from "tippy.js"
```

## Mention Suggestion Popup Renderer

```bash
grep -A 5 'function mentionSuggestion' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js | head -15
```

```output
function mentionSuggestion(getMembers) {
  return {
    items: ({ query }) => {
      return getMembers()
        .filter(m => m.username.toLowerCase().includes(query.toLowerCase()))
        .slice(0, 8)
    },
```

## Mention Chip Styling with Role Color

```bash
grep -B 2 -A 8 'mention-suggestion-item' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/css/app.css | head -30
```

```output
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
```

## Mention Rendering in Markdown Module

```bash
grep -A 15 'def highlight_mentions' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app_web/live/chat_live.ex | head -25
```

```output
  def highlight_mentions(content, members \\ []) do
    member_map =
      members
      |> Enum.reduce(%{}, fn m, acc ->
        username = m.user.username || m.user.email
        color = if(m.role, do: m.role.color, else: "#F5EDE6")
        Map.put(acc, String.downcase(username), %{user_id: m.user_id, color: color})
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

## RichEditor Hook Registered in app.js

```bash
grep -A 3 'import RichEditor' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/app.js
```

```output
import RichEditor from "./rich-editor"
```

## Editor Form Integration in chat_live.html.heex

```bash
grep -A 8 'phx-hook="RichEditor"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app_web/live/chat_live.html.heex | head -15
```

```output
  phx-hook="RichEditor"
  class="flex items-center bg-flint-input rounded-lg px-4"
>
  <label class="cursor-pointer text-flint-muted hover:text-flint-text mr-2">
    <.live_file_input upload={@uploads.attachment} class="hidden" />
    <.icon name="hero-paper-clip" class="size-5" />
  </label>
  <div
```

## Hidden Input for Markdown Serialization

```bash
grep -B 2 'name="message\[content\]"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app_web/live/chat_live.html.heex | head -5
```

```output
  </div>
  <input type="hidden" name="message[content]" value="" />
  <button
```

## Markdown Shortcuts in Editor

```bash
grep -A 10 'toMarkdown' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js | head -20
```

```output
function toMarkdown(doc) {
  let out = ""
  doc.content.forEach((node, _offset, index) => {
    if (index > 0 && node.type.name !== "listItem") out += "\n"
    out += serializeNode(node)
  })
  return out.trim()
}
```

## Markdown Serialization for Code Blocks

```bash
grep -A 3 'codeBlock' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js
```

```output
    case "codeBlock":
      return "```\n" + node.textContent + "\n```\n"
```

## Markdown Serialization for Mentions

```bash
grep -A 3 'case "mention"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js
```

```output
    case "mention":
      result += `@${child.attrs.id}`
      return
```

## Enter to Submit, Shift+Enter for Newline

```bash
grep -B 2 -A 10 'if (event.key === "Enter"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js | head -18
```

```output
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault()
            const content = toMarkdown(view.state.doc)
            if (content.trim() === "") return true
            hiddenInput.value = content
            hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
            this.el.closest("form").requestSubmit()
            return true
          }
```

## Editor Clear on Message Sent

```bash
grep -A 5 'handleEvent("message_sent"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js
```

```output
    this.handleEvent("message_sent", () => {
      this.editor.commands.clearContent()
      hiddenInput.value = ""
      hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
    })
```

## Emoji Insertion Event Handler

```bash
grep -A 4 'handleEvent("insert_emoji"' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/assets/js/rich-editor.js
```

```output
    this.handleEvent("insert_emoji", ({ emoji }) => {
      this.editor.commands.insertContent(emoji)
      this.editor.commands.focus()
    })
```

## Member Data Passed to Editor Hook

```bash
grep -B 3 'data-members=' /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat/lib/chat_app_web/live/chat_live.html.heex | head -8
```

```output
  <div
    data-rich-editor
    data-placeholder={"Message ##{@channel.name}"}
    data-members={Jason.encode!(Enum.map(@members, fn m ->
      %{
        id: m.user.username || m.user.email,
        user_id: m.user_id,
```

## Summary

Phase 29 successfully replaced the plain text input with a full-featured rich text editor powered by TipTap. The implementation includes:

1. **Five TipTap NPM packages** installed in `assets/package.json` for core editor, mention extension, placeholder support, and popup positioning (tippy.js)

2. **RichEditor JS hook** (~18KB) with:
   - TipTap Editor initialization with StarterKit and extensions
   - Markdown serialization (toMarkdown function)
   - @Mention suggestion popup using tippy.js with member filtering
   - Enter to submit, Shift+Enter for newline
   - Event handlers for message_sent (clear), insert_emoji, and updated lifecycle

3. **Markdown module enhancement** (highlight_mentions) that:
   - Maps members to their role colors
   - Renders @mentions as colored spans with role-specific styling
   - Uses Regex to find @username patterns in stored markdown

4. **Form integration** with:
   - Hidden `<input name="message[content]">` to store serialized markdown
   - `<div data-rich-editor>` container where TipTap mounts
   - `data-members` JSON attribute providing member data to the JS hook
   - Support for existing emoji picker and file uploads

5. **Comprehensive CSS** for editor elements including mention chips, suggestion popup, and role-colored styling

Phase 29 maintains backward compatibility (messages still stored as markdown) while providing a modern rich text editing experience with @mentions, markdown shortcuts, and role-based visual hierarchy.
