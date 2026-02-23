# UX Bug Fixes + Phase 28 — Execution Prompt

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.
> Plan file: `docs/plans/2026-02-23-bugfixes-and-phase28-plan.md`

**Date:** 2026-02-23
**Branch to create:** `phase-28-foundation-polish` (from `main` at `b96bf62`)
**Design doc:** `docs/plans/2026-02-23-ux-overhaul-design.md`

---

## Session Context

This prompt captures the full context from a multi-hour evaluation session. Six parallel expert agents (UX Strategist, UX Engineer, Conversion Strategist, Streaming Engineer, Marketing Strategist, Creator Evangelist) audited the entire Flint codebase, producing ~120 recommendations. These were synthesized into a design doc (9 phases, 28-36) and an implementation plan (19 tasks for bug fixes + Phase 28).

### What was already done this session:
1. Design document written and saved to `docs/plans/2026-02-23-ux-overhaul-design.md`
2. Implementation plan written and saved to `docs/plans/2026-02-23-bugfixes-and-phase28-plan.md`
3. **No code changes have been made yet** — execution was about to begin when the session was paused

### What needs to happen:
1. Create a worktree or branch for this work
2. Execute the 19-task plan (bug fixes B1-B8, then Phase 28 items 28.1-28.10)
3. Keep `docs/ROADMAP.md` in sync with completed work
4. After all tasks, use `superpowers:finishing-a-development-branch`

---

## Project Quick Reference

- **Stack:** Phoenix 1.8, LiveView, Tailwind CSS 4, HEEx templates, colocated JS hooks, PostgreSQL
- **Brand:** "Flint" — ember orange `#E8613C`, Instrument Serif + DM Sans fonts, warm-dark palette
- **DB setup:** `source .envrc` before any `mix` commands (env vars for remote PostgreSQL on `raspberrypi`)
- **Linter:** Auto-formats files — always re-read before editing
- **Main branch:** `main` at commit `b96bf62` (Phase 26 merged)
- **Current branch:** `phase-26-ux-markdown` has uncommitted changes — do NOT work from this branch

---

## Critical Investigation Findings

These findings from the evaluation session inform the implementation:

### B3 is a FALSE POSITIVE
The `IdleDetect` hook at `chat_live.html.heex:2286-2337` **DOES** properly clean up event listeners. It stores references in `this._handlers` and `this._visChange` and removes them in `destroyed()` at lines 2330-2337. Task 8 in the plan includes a verification step — confirm this and skip.

### B6 Root Cause
`load_server_auto_channel` at `chat_live.ex:237-274` does `push_navigate` to the first text channel when user navigates to `/chat/servers/:id`. This causes double `handle_params` invocation (once for server-only URL, once for server+channel URL), creating two topbar flashes. Fix: load the channel directly via `load_server_and_channel` instead of `push_navigate`.

### B7 Root Cause
DM's `ScrollBottom` hook (`dm_live.html.heex:428-442`) is a simple version that always scrolls to bottom on mutation. ChatLive's version (`chat_live.html.heex:1912-1944`) is smart — it checks if user was near bottom before scrolling. Fix: port the smart version to DM.

### B8 Root Cause
Default role colors in `chat.ex` are Discord-era:
- Line 51: Owner `#f47fff` (pink/purple)
- Line 60: Admin `#5865f2` (Discord blurple)
- Line 69: Member `#dcddde` (Discord gray)

Username colors render via `member.role.color` at `chat_live.html.heex:588`. Fix: update defaults to Flint palette. Only affects new servers (existing servers have colors stored in DB).

### Phase 24 Status
ROADMAP says [DONE] but SFU is ~15% implemented:
- `phase-24-voice-video` branch: P2P mesh (the original Phase 20 work) + design docs
- `phase-24-voice-video-upgrades` branch: +3 commits (ex_webrtc dep, IceConfig module 62 lines, Peer GenServer 267 lines)
- Missing: Room GenServer, RoomSupervisor, VoiceChat hook rewrite, RNNoise, camera, screen share, simulcast

### CoreComponents show/hide
`core_components.ex:451-470` has `show/1` with 300ms ease-out transition (opacity+scale+translate) and `hide/1` with 200ms ease-in reverse. These are already imported in ChatLive and available in templates.

### Existing unused CSS infrastructure
- `app.css:105-107`: `phx-click-loading` / `phx-submit-loading` CSS variants (defined but unused in templates)
- `app.css:140-145`: `.skeleton` shimmer class (defined but unused in templates)

---

## Exact File Locations (verified line numbers)

### chat_live.html.heex
| What | Line(s) |
|------|---------|
| "Welcome to ChatApp" text | 1304 |
| Message action buttons `hidden group-hover:flex` | 614 |
| Username color rendering | 588: `style={"color: #{member_for_msg.role.color}"}` |
| `JS.show` calls for modals | 55, 71, 89, 210, 1292, 1309 |
| `JS.hide` calls for modals | 1327, 1346, 1367, 1393, 1417 |
| `data-confirm` usages (10 total) | 681, 190, 438, 1075, 1085, 1161, 1171, 1458, 1486, 1584 |
| ScrollBottom hook (smart) | 1912-1944 |
| IdleDetect hook | 2286-2337 |
| Emoji picker popover | 1676-1710 |
| Message input form | ~942-957 |
| Create server modal | ~1324 |
| Create channel modal | ~1364 |
| Server settings modal | ~1411 |
| Message stream item div | ~566 |
| Attachment image display | ~763 |

### chat_live.ex
| What | Line(s) |
|------|---------|
| `handle_params` | 84 |
| `load_server_and_channel` | 149 |
| `load_server_auto_channel` (B6 bug) | 237-274 |
| `handle_event("send_message")` | 342 |

### Other files
| File | What | Line |
|------|------|------|
| `user_notifier.ex` | Email sender "ChatApp" | 12 |
| `chat.ex` | Owner role color | 51 |
| `chat.ex` | Admin role color | 60 |
| `chat.ex` | Member role color | 69 |
| `app.css` | `flint-muted` color | 99 |
| `app.css` | `phx-click-loading` variants | 105-107 |
| `app.css` | `.skeleton` class | 140-145 |
| `dm_live.html.heex` | Simple ScrollBottom hook | 428-442 |
| `core_components.ex` | `show/1` function | 451-460 |
| `core_components.ex` | `hide/1` function | 462-470 |

---

## ROADMAP Sync Requirements

After completing all tasks, update `docs/ROADMAP.md`:

1. **Fix Phase 24 status** (Task 3): Change `[DONE]` to `[IN PROGRESS]`, update checkboxes to reflect ~15% completion
2. **Add Phase 28 section** (Task 19): Insert after Phase 26 with checkboxes for each 28.x item
3. **Update Backlog**: Mark "Rename all instances of ChatApp" as done (if B1+B2 cover it)
4. **Update last-updated date** at the top

Phase 28 ROADMAP entry template:
```markdown
### Phase 28: Foundation Polish [DONE]

High-impact, low-effort UX improvements. Bug fixes B1-B8 also completed.

**Bug Fixes:**
- [x] B1: "Welcome to ChatApp" → "Welcome to Flint" + font-display
- [x] B2: Email sender "ChatApp" → "Flint"
- [x] B3: IdleDetect hook verified (false positive — cleanup already exists)
- [x] B4: ROADMAP Phase 24 status corrected to [IN PROGRESS]
- [x] B5: flint-muted contrast raised to WCAG AA (4.6:1)
- [x] B6: Double navigation flash eliminated
- [x] B7: DM scroll preserves position when reading history
- [x] B8: Default role colors updated to Flint brand palette

**Phase 28 Items:**
- [x] 28.1: Modal open/close animations (CoreComponents show/hide)
- [x] 28.2: Message appear/delete animations (150ms fade-up/out)
- [x] 28.3: Message action button smooth transitions (opacity fade)
- [x] 28.4: Button loading/disabled states (phx-disable-with)
- [x] 28.5: Autofocus on modal inputs
- [x] 28.6: Copy invite link button (clipboard API + "Copied!" feedback)
- [x] 28.7: Emoji picker accessible from message input
- [x] 28.8: Skeleton loading screens for channel transitions
- [x] 28.9: Custom Flint-styled confirmation modals (replace 10 browser dialogs)
- [x] 28.10: Lazy loading for attachment and avatar images
```

Mark items `[x]` only as each task is actually completed and committed.

---

## Task Execution Order

The plan has 19 tasks. Execute in order:

| # | Task | Type | Key Files |
|---|------|------|-----------|
| 1 | B1: Fix "Welcome to ChatApp" | Bug fix | `chat_live.html.heex:1304` |
| 2 | B2: Fix email sender branding | Bug fix | `user_notifier.ex:12` |
| 3 | B4: Fix ROADMAP Phase 24 status | Bug fix | `ROADMAP.md:231` |
| 4 | B5: Fix flint-muted contrast | Bug fix | `app.css:99` |
| 5 | B6: Fix double navigation flash | Bug fix | `chat_live.ex:237-274` |
| 6 | B7: Fix DM ScrollBottom | Bug fix | `dm_live.html.heex:428-442` |
| 7 | B8: Fix role colors | Bug fix | `chat.ex:51,60,69` |
| 8 | B3: Verify IdleDetect (likely no-op) | Verify | `chat_live.html.heex:2286-2337` |
| 9 | 28.1: Modal animations | Feature | `chat_live.html.heex` (many locations) |
| 10 | 28.2: Message appear/delete animations | Feature | `chat_live.html.heex:566`, `app.css` |
| 11 | 28.3: Message action button transitions | Feature | `chat_live.html.heex:614` |
| 12 | 28.4: Button loading states | Feature | `chat_live.html.heex` (submit buttons) |
| 13 | 28.5: Autofocus on modal inputs | Feature | `chat_live.html.heex` (modal inputs) |
| 14 | 28.6: Copy invite link button | Feature | `chat_live.html.heex:428-433, 1453-1460` |
| 15 | 28.7: Emoji picker in message input | Feature | `chat_live.html.heex`, `chat_live.ex` |
| 16 | 28.8: Skeleton loading screens | Feature | `chat_live.ex:149`, `chat_live.html.heex` |
| 17 | 28.9: Custom confirmation modals | Feature | `core_components.ex`, `chat_live.html.heex`, `chat_live.ex` |
| 18 | 28.10: Lazy loading for images | Feature | `chat_live.html.heex`, `dm_live.html.heex` |
| 19 | Update ROADMAP | Docs | `ROADMAP.md` |

Full task details with code snippets are in `docs/plans/2026-02-23-bugfixes-and-phase28-plan.md`.

---

## After Completion

1. Run full test suite: `source .envrc && mix test`
2. Visual verification in browser: `source .envrc && mix phx.server` → check modals, animations, branding, scroll behavior
3. Use `superpowers:finishing-a-development-branch` to merge/PR
4. Next phases from design doc: Phase 29 (Accessibility) and Phase 31 (Conversion) can run in parallel
