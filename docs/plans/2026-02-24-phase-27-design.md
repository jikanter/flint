# Phase 27: Infrastructure & Quality — Bug Fixes + Desktop Polish

**Date:** 2026-02-24
**Status:** Approved
**Branch:** worktree-desktop-fixes

## Overview

Phase 27 addresses 4 user-facing bugs from the roadmap plus full desktop app hardening and polish. Work is organized into 3 groups by system boundary.

## Group 1: Phoenix/LiveView Fixes

### 1a. Chat box not clearing after send
**Problem:** Server resets form changeset correctly but LiveView DOM patching doesn't clear the input value.
**Fix:** Add form reset mechanism — extend the InsertEmoji hook (or add a new hook) with an `updated()` callback that resets the input when the form changeset is empty. Alternative: use JS push command to clear the field on successful send.

### 1b. @mentions not clickable
**Problem:** `highlight_mentions/1` renders mentions as plain `<span>` with no link or click handler.
**Fix:** Change signature to `highlight_mentions/2` accepting members list. Look up @username against members, render matched mentions as `<a href="/profile/{user_id}" data-phx-link="redirect">` with existing styling. Unmatched mentions stay as styled spans. Update all 3 call sites (main messages, thread parent, thread replies).

### 1c. Image upload not working
**Problem:** Path uses `:code.priv_dir(:chat_app)` (absolute compiled path) inconsistently. Missing `File.mkdir_p!` before write.
**Fix:** Normalize to relative path pattern (like working emoji handler). Ensure `File.mkdir_p!(Path.dirname(dest))` before `File.cp!`. Use `uploads/messages/` subdirectory.

### 1d. User link branding (blurple)
**Status:** Already fixed. No remaining blurple references found in codebase. Mark as done.

## Group 2: Desktop Bridge (JS)

### 2a. Badge count selector hardening
**Problem:** Brittle CSS class selector `[class*="bg-red-500"][class*="rounded-full"]` in desktop-bridge.js.
**Fix:** Add `data-badge-type="mention"` attribute to mention count spans in .heex templates. Update bridge to query `[data-badge-type="mention"]`.

### 2b. PTT state machine robustness
**Problem:** PTT release always mutes regardless of previous state. Doesn't track deafened state.
**Fix:** Track deafened state separately. On release, restore previous mute/deafen state rather than always muting.

### 2c. Notification mock completeness
**Problem:** FlintNotification class missing addEventListener/removeEventListener and event handler properties.
**Fix:** Add stub methods for addEventListener, removeEventListener, onshow, onerror, onclose.

### 2d. Offline error boundary
**Problem:** Blank white window if Phoenix server is unreachable.
**Fix:** Detect server unreachable via WebView load failure. Show Flint-branded "Connecting..." overlay with retry button. Use ember glow animation.

## Group 3: Desktop App (Rust)

### 3a. Deep link validation
**Problem:** No validation on deep link paths — any URL accepted.
**Fix:** Whitelist allowed prefixes: `invite/`, `chat/servers/`, `dm/`. Reject unknown paths.

### 3b. Tray status sync to server
**Problem:** Tray status menu (Online/Idle/DND) only updates local checkbox UI, not server-side.
**Fix:** Emit `status_changed` event to WebView. Add bridge listener that dispatches LiveView event to update Presence.

### 3c. Splash/loading screen
**Problem:** Stub index.html shows blank while Phoenix loads.
**Fix:** Replace with Flint-branded loading screen using ember glow pulse animation. Hidden once WebView connects.

### 3d. Logging
**Problem:** No debug logging for desktop-specific flows.
**Fix:** Add `log` crate for Rust-side logging. Add console.log breadcrumbs in bridge for desktop flows.

## Testing Strategy

- Phoenix fixes: Run existing test suite + manual verification
- Desktop bridge: Manual testing in Tauri dev mode
- Desktop app: `cargo build` verification + manual testing

## Approach

Grouped by system (Approach A). Implemented via parallel agents — one per group. Each group can be tested independently.
