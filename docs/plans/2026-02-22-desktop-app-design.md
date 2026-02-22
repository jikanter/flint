# Phase 23: Flint Desktop App — Design Document

**Date:** 2026-02-22
**Framework:** Tauri v2 (Rust)
**Architecture:** WebView wrapper around Phoenix LiveView server

---

## 1. Vision

Flint's desktop app is how creators *live* in their community. It's always running, always reachable — a persistent presence on their machine that makes managing a community feel effortless. The desktop app is the difference between "I'll check my community later" and "my community is right here."

For creators, the desktop app unlocks:
- **Never miss a moment** — native notifications that work even when the browser is closed
- **Seamless voice hosting** — push-to-talk with a global hotkey, no browser tab required
- **One-click access** — system tray, auto-launch, deep links from social posts
- **Professional presence** — a real app, not a browser tab. Signals to your community that this platform is serious

---

## 2. Architecture

### 2.1 WebView Wrapper Model

The desktop app is a thin Tauri v2 shell around the existing Phoenix LiveView application. All UI rendering, business logic, and real-time communication remain server-side. The Tauri layer adds native OS capabilities that browsers cannot provide.

```
┌───────────────────────────────────────┐
│  Tauri v2 App Process (Rust)          │
│                                       │
│  ┌─────────────┐  ┌───────────────┐   │
│  │ System Tray │  │ Global Hotkey │   │
│  │ (tray.rs)   │  │ (hotkeys.rs)  │   │
│  └──────┬──────┘  └───────┬───────┘   │
│         │    IPC Bridge    │          │
│  ┌──────┴──────────────────┴───────┐  │
│  │       WebView (WKWebView)       │  │
│  │                                 │  │
│  │   Phoenix LiveView App          │  │
│  │   ┌─────────────────────────┐   │  │
│  │   │ desktop-bridge.js       │   │  │
│  │   │ - intercepts notify     │   │  │
│  │   │ - relays PTT events     │   │  │
│  │   │ - syncs tray state      │   │  │
│  │   └─────────────────────────┘   │  │
│  └─────────────────────────────────┘  │
│                                       │
│  ┌─────────────┐  ┌───────────────┐   │
│  │ Deep Links  │  │ Auto-Update   │   │
│  │ flint://    │  │ (GitHub Rel.) │   │
│  └─────────────┘  └───────────────┘   │
└───────────────────────────────────────┘
```

### 2.2 Communication: Tauri ↔ WebView

**Tauri → WebView (Events):**
- `ptt-press` / `ptt-release` — global push-to-talk key state
- `deep-link-navigate` — URL from `flint://` scheme
- `app-focus` — window brought to foreground (from tray click or notification)

**WebView → Tauri (Commands):**
- `update_tray_state` — online/idle/dnd/offline status for tray icon
- `send_notification` — title, body, icon for native notification
- `set_badge_count` — unread count for dock badge (macOS)
- `get_autostart` / `set_autostart` — auto-launch preference
- `check_for_updates` — trigger update check

**Detection:** The WebView JS checks for `window.__TAURI__` to determine if running in desktop context. When detected, `desktop-bridge.js` activates and overrides browser-based notification/idle behavior.

### 2.3 Project Structure

```
chat_app/
├── desktop/                    ← NEW Tauri v2 project
│   ├── src-tauri/
│   │   ├── src/
│   │   │   ├── main.rs         (app entry, window config, plugin registration)
│   │   │   ├── tray.rs         (system tray menu and icon management)
│   │   │   ├── hotkeys.rs      (global shortcut registration and IPC)
│   │   │   ├── commands.rs     (IPC command handlers for WebView → Rust)
│   │   │   └── lib.rs          (module declarations)
│   │   ├── Cargo.toml          (tauri v2 + plugin dependencies)
│   │   ├── tauri.conf.json     (app metadata, window, plugins, deep links)
│   │   ├── capabilities/
│   │   │   └── default.json    (permission grants for plugins)
│   │   └── icons/              (auto-generated from Flint logo)
│   ├── src/
│   │   └── index.html          (minimal redirect stub)
│   ├── package.json            (tauri CLI + dev dependencies)
│   └── README.md
├── assets/
│   └── js/
│       └── desktop-bridge.js   ← NEW bridge script
└── ...
```

---

## 3. Feature Specifications

### 3.1 System Tray

**Purpose:** Persistent presence in the OS menu bar. The app is always one click away.

**Tray icon:** Flint spark mark (ember orange on transparent). Three variants:
- Default — full color spark (online/active)
- Dimmed — gray spark (idle/away)
- Badge dot — small red dot overlay (unread notifications)

**Tray menu:**
```
┌─────────────────────────┐
│  Flint                  │
│  ● Online               │
├─────────────────────────┤
│  ○ Online               │
│  ◐ Idle                 │
│  ⊘ Do Not Disturb       │
├─────────────────────────┤
│  ☐ Launch on Startup    │
│  Check for Updates...   │
├─────────────────────────┤
│  Quit Flint             │
└─────────────────────────┘
```

**Window behavior:**
- Closing the window minimizes to tray (does not quit the app)
- Clicking tray icon toggles window visibility
- `Cmd+Q` actually quits the app
- Window position/size remembered between sessions

**Status sync:** When the user's Presence status changes in the Phoenix app (online → idle via IdleDetect hook), the WebView sends `update_tray_state` to update the tray icon variant.

### 3.2 Global Push-to-Talk

**Purpose:** Let creators host voice sessions without keeping the app focused. Essential for streamers who use voice while gaming/creating.

**Default shortcut:** `CmdOrCtrl+Shift+Space` (configurable)

**Behavior:**
1. User presses and holds the PTT key combination
2. Tauri captures the global shortcut (works even when app is not focused)
3. Tauri emits `ptt-press` event to WebView
4. `desktop-bridge.js` receives the event and:
   - If user is in a voice channel and currently muted → unmute via the existing `setMuted(false)` path
   - If user is not in a voice channel → no-op
5. User releases the key combination
6. Tauri emits `ptt-release` event
7. Bridge re-mutes via `setMuted(true)`

**Visual feedback:** When PTT is active, a small indicator appears in the app (handled by the WebView, not native UI). The system tray tooltip updates to show "Push-to-Talk active."

**Edge cases:**
- If user is already unmuted (open mic mode), PTT does nothing — it doesn't force-mute on release
- If user switches away from voice channel while holding PTT, release is handled gracefully
- PTT state is tracked in the bridge to prevent stuck-unmute if the release event is missed

### 3.3 Native Notifications

**Purpose:** Notifications that work even when the browser window is hidden or minimized. More reliable than browser Notification API and respects OS notification settings.

**Integration approach:** The existing `BrowserNotify` hook pushes `browser_notify` events with `{title, body, is_mention}`. In desktop context, `desktop-bridge.js` intercepts these before the browser Notification API and routes to Tauri's native notification plugin instead.

**Notification behavior:**
| Event | Desktop Notification? | Sound? |
|-------|----------------------|--------|
| Message in active channel, window focused | No | No |
| Message in active channel, window hidden | Yes | Default |
| Message in other channel, is @mention | Yes | Mention sound |
| Message in other channel, not mention | Yes (if not DND) | Default |
| DM received | Yes | DM sound |
| DND mode active | No (all suppressed) | No |

**Click action:** Clicking a notification brings the Flint window to front and navigates to the relevant channel/DM.

**macOS Dock badge:** Unread count displayed on dock icon. Updated via `set_badge_count` command from WebView whenever unread counts change.

### 3.4 Auto-Launch on Startup

**Purpose:** Flint starts when the computer starts. Community is always accessible.

**Implementation:** Tauri's `autostart` plugin. Toggle via system tray menu checkbox ("Launch on Startup").

**Behavior:**
- When enabled, Flint launches minimized to tray on system boot
- Does not open a window — just sits in the tray
- User clicks tray icon to open the window when ready
- Preference persisted via Tauri's store plugin

### 3.5 Deep Link Handling

**Purpose:** Clickable invite links in social media, Discord, emails, etc. that open directly in the Flint desktop app.

**URL scheme:** `flint://`

**Supported routes:**
| Deep Link | Action |
|-----------|--------|
| `flint://invite/{CODE}` | Navigate to `/invite/{CODE}` (accept server invite) |
| `flint://chat/servers/{ID}` | Navigate to server |
| `flint://chat/servers/{ID}/channels/{ID}` | Navigate to specific channel |
| `flint://dm/{ID}` | Navigate to DM conversation |

**Flow:**
1. User clicks `flint://invite/abc123` in a tweet, email, etc.
2. OS opens Flint (or brings to foreground if already running)
3. Tauri's deep-link plugin captures the URL
4. Emits `deep-link-navigate` event to WebView with the path
5. `desktop-bridge.js` calls `liveSocket.redirect()` or `window.location.href` to navigate

**Registration:** Tauri v2 registers the `flint://` scheme in the OS via `tauri.conf.json` deep-link plugin configuration. On macOS this uses the Info.plist `CFBundleURLTypes`.

### 3.6 Auto-Update

**Purpose:** Keep the desktop app current without manual downloads. Reduces friction for creators who aren't technical.

**Implementation:** Tauri's updater plugin with GitHub Releases as the update source.

**Update flow:**
1. On app launch, check GitHub Releases endpoint for new version
2. If update available, show non-intrusive notification: "Flint v1.x.x available — Restart to update"
3. Also accessible via tray menu: "Check for Updates..."
4. User confirms → Tauri downloads and applies update → app restarts
5. No forced updates — user controls when to restart

**Release artifacts:** Tauri builds produce platform-specific installers:
- macOS: `.dmg` (universal binary for Intel + Apple Silicon)
- Future: Windows `.msi`, Linux `.AppImage`

**Signing:** macOS builds signed with developer certificate for Gatekeeper. (Specific signing setup deferred to deployment configuration.)

### 3.7 Keyboard Shortcuts (Desktop-Enhanced)

Beyond push-to-talk, the desktop app registers additional global shortcuts for power users and creators who manage their community hands-free:

| Shortcut | Action | Scope |
|----------|--------|-------|
| `CmdOrCtrl+Shift+Space` | Push-to-talk (hold) | Global |
| `CmdOrCtrl+Shift+M` | Toggle mute | Global |
| `CmdOrCtrl+Shift+D` | Toggle deafen | Global |
| `CmdOrCtrl+K` | Open search | In-app |
| `CmdOrCtrl+,` | Open settings | In-app |

Global shortcuts work when the app is not focused. In-app shortcuts only work when the Flint window is active (implemented via WebView JS, not Tauri global shortcuts).

---

## 4. Desktop Bridge (JS Integration Layer)

The bridge is the key integration piece. It's a JS module loaded in the Phoenix app that detects the Tauri desktop context and wires up native integrations.

### 4.1 Bridge Responsibilities

```javascript
// assets/js/desktop-bridge.js (conceptual)

// 1. Detect desktop context
const isDesktop = !!window.__TAURI__;

// 2. Override notifications
//    Intercept BrowserNotify hook events → route to native
//    via invoke("send_notification", { title, body })

// 3. Relay PTT events
//    Listen for ptt-press/ptt-release from Tauri
//    → dispatch to VoiceChat hook's setMuted()

// 4. Sync tray state
//    Listen for Presence changes → invoke("update_tray_state", { status })
//    Listen for unread count changes → invoke("set_badge_count", { count })

// 5. Handle deep link navigation
//    Listen for deep-link-navigate → window.location or liveSocket redirect

// 6. Suppress browser notification permission prompts
//    No need for Notification.requestPermission() in desktop context
```

### 4.2 Hook Integration

The bridge must integrate with existing colocated hooks without modifying them. Strategy:

- **BrowserNotify:** The bridge monkey-patches `window.Notification` constructor to intercept and redirect to native. The existing hook code runs unchanged but notifications go native.
- **VoiceChat:** The bridge dispatches synthetic events or directly calls the hook's `setMuted()` method via a `window.__flintVoice` interface that the VoiceChat hook exposes.
- **IdleDetect:** In desktop mode, idle detection can also factor in OS-level idle state (via Tauri commands), but the existing hook is sufficient for MVP.

---

## 5. Creator-Focused UX Details

### 5.1 First Launch Experience

1. User downloads `.dmg` from Flint website
2. Drag to Applications, launch
3. Flint opens full-screen WebView to `/users/register` or `/users/log-in`
4. After login, prompt: "Keep Flint in your menu bar?" → enables auto-launch + tray
5. Prompt: "Enable push-to-talk?" → sets up global shortcut with a test

### 5.2 Window Management

- **Single window** for MVP (multi-window pop-outs deferred)
- **Minimum size:** 800x600
- **Default size:** 1200x800
- **Remember position/size** between sessions (Tauri window state plugin)
- **Close button:** Minimizes to tray (with one-time tooltip: "Flint is still running in your menu bar")
- **Cmd+Q or Quit from tray:** Actually quits

### 5.3 Tray-Based Quick Actions for Creators

The system tray provides quick access without opening the full window:

- See online member count at a glance (tray tooltip: "Flint — 12 members online")
- Status toggle without opening app (right-click → status submenu)
- Quick mute/unmute if in voice (shown in tray menu when in voice channel)

### 5.4 Notification Grouping for Active Communities

Creators with active communities would be overwhelmed by per-message notifications. The native notification system groups intelligently:

- Messages in the same channel within 30 seconds are grouped into one notification
- Mentions always get their own notification (never grouped)
- DMs always get their own notification
- When DND is on, all notifications are silenced (but unread badge still updates)

---

## 6. Development Workflow

### 6.1 Local Development

```bash
# Terminal 1: Start Phoenix server
cd chat_app && source .envrc && mix phx.server

# Terminal 2: Start Tauri dev mode
cd chat_app/desktop && cargo tauri dev
```

Tauri opens a WebView pointing to `http://localhost:4000`. Phoenix LiveReload works as normal — changes to templates/CSS/JS reflect immediately in the desktop app window.

### 6.2 Building for Distribution

```bash
cd chat_app/desktop && cargo tauri build
```

Produces:
- `desktop/src-tauri/target/release/bundle/dmg/Flint_1.0.0_aarch64.dmg`
- `desktop/src-tauri/target/release/bundle/macos/Flint.app`

### 6.3 Configuration

`tauri.conf.json` key settings:
```json
{
  "productName": "Flint",
  "identifier": "chat.getflint.desktop",
  "app": {
    "windows": [{
      "title": "Flint",
      "url": "http://localhost:4000",  // dev
      "width": 1200,
      "height": 800,
      "minWidth": 800,
      "minHeight": 600
    }]
  },
  "plugins": {
    "deep-link": { "desktop": { "schemes": ["flint"] } },
    "updater": { "endpoints": ["https://github.com/..."] },
    "autostart": {},
    "notification": {},
    "global-shortcut": {}
  }
}
```

---

## 7. Security Considerations

- **WebView URL restriction:** Only allow navigation to the configured Phoenix server origin. Prevent the WebView from loading arbitrary external URLs.
- **IPC validation:** All Tauri commands validate input. `send_notification` sanitizes title/body. `deep-link-navigate` validates the path matches expected route patterns.
- **No secrets in client:** The desktop app stores no authentication tokens — session management is handled entirely by the Phoenix app via cookies in the WebView.
- **Update signature verification:** Tauri updater verifies release signatures before applying updates.

---

## 8. Scope Boundaries

**In scope (Phase 23):**
- Tauri v2 project scaffold with Flint branding
- System tray with status menu and window management
- Global push-to-talk hotkey (configurable)
- Native notifications (replacing browser Notification API)
- Auto-launch on startup
- Deep link handling (`flint://` scheme)
- Auto-update via GitHub Releases
- Desktop bridge JS for hook integration
- macOS build (Apple Silicon primary, universal binary)

**Out of scope (future phases):**
- Windows/Linux builds (Phase 24+)
- Multi-window pop-outs (voice in separate window)
- Screen sharing via native capture (Phase 24)
- Audio device selection UI (Phase 24)
- Offline mode / service worker caching
- Custom titlebar / frameless window
- Tray-based mini player for voice
- App store distribution (Mac App Store)

---

## 9. Success Criteria

1. Creator can install Flint.app, log in, and use all existing features (chat, voice, DMs) without browser
2. Push-to-talk works globally while creator is in another app (e.g., OBS, game, DAW)
3. Notifications appear natively and clicking them navigates to the right channel
4. App launches on system boot and sits in tray until needed
5. Invite links (`flint://invite/CODE`) open directly in the desktop app
6. Updates install seamlessly with one-click restart
7. Closing the window doesn't disconnect from voice — app stays alive in tray
