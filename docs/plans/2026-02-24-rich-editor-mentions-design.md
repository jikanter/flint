# Rich Text Editor with @Mentions — Design

## Overview

Replace the plain `<input type="text">` message box with a TipTap (ProseMirror) rich text editor. Add an @mention system with a floating user selector popup, role-colored mention chips, and markdown input shortcuts.

## Architecture

The editor is purely a frontend concern. Messages are still stored as markdown strings. No schema changes.

```
TipTap editor → serialize to markdown → hidden input → phx-submit → server
Server → store as markdown string → render via Markdown module (with mention spans)
```

### Components

**1. RichEditor JS Hook**
- Manages TipTap editor lifecycle within the LiveView form
- Extensions: StarterKit, Mention, Placeholder
- Markdown shortcuts: `**bold**`, `*italic*`, `~~strike~~`, `` `code` ``, ``` ```block``` ```, `> quote`, `- list`, `1. list`
- On update: serialize to markdown, write to hidden `<input>`
- Enter submits, Shift+Enter inserts newline
- Handles `message_sent` and `insert_emoji` push events
- Dispatches `typing` keydown events (throttled)

**2. @Mention Extension**
- TipTap's `@tiptap/extension-mention` with custom suggestion renderer
- Trigger: `@` character opens floating dropdown (cursor-anchored via tippy.js)
- Data: `@members` assign passed to hook as data attribute (JSON)
- Client-side filtering by username
- Display: avatar, username, online indicator, role color
- Selection: arrow keys + Enter, or click
- Renders as styled chip (role-colored bg at 20% opacity, role-colored text)
- Backspace deletes entire chip
- Serializes as `@username` in markdown output

**3. Mention Rendering (Display)**
- Extend `Markdown.render/1` to detect `@username` patterns
- Wrap in `<span class="mention" style="color: {role_color}">@username</span>`
- Requires passing channel members to the render function

**4. Styling**
- Editor container: matches current input (`bg-flint-input`, rounded-lg, same padding)
- Mention chips in editor: pill, role-colored bg/text, small avatar
- Mention popup: `bg-flint-server`, `border-flint-border`, matches app popovers
- Inline formatting: code uses `bg-flint-channel`, blockquote border uses `flint-ember`

### NPM Dependencies
- `@tiptap/core`, `@tiptap/pm`, `@tiptap/starter-kit`
- `@tiptap/extension-mention`
- `@tiptap/extension-placeholder`
- `tippy.js`

### What Stays the Same
- Form submission (`phx-submit="send_message"`)
- Message storage (markdown string, no schema changes)
- Server-side handling (Chat context unchanged)
- Emoji picker (adapted to new hook events)

## Formatting Features

**Tier 1:** Bold, italic, strikethrough, inline code, code blocks, @mentions, auto-links
**Tier 2:** Bulleted/numbered lists, block quotes, spoiler text, markdown shortcuts
