# Phase 23: Flint Desktop App — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build a Tauri v2 desktop app that wraps the Phoenix LiveView app with native OS integrations: system tray, global push-to-talk, native notifications, auto-launch, deep links, and auto-update.

**Architecture:** Thin Tauri v2 WebView shell pointing at the Phoenix server (localhost:4000 in dev). A `desktop-bridge.js` script detects the Tauri context and wires native features into existing LiveView hooks (BrowserNotify, VoiceChat, IdleDetect). All UI stays server-rendered.

**Tech Stack:** Tauri v2 (Rust), macOS WKWebView, Phoenix LiveView (existing), TypeScript/JS bridge

---

## Step 1: Scaffold the Tauri v2 project

Create the `desktop/` directory structure with Tauri v2 initialized. Do NOT use the interactive `create-tauri-app` — instead manually scaffold to control the structure exactly.

**Files:**

- Create: `desktop/package.json`
- Create: `desktop/src/index.html`
- Create: `desktop/src-tauri/Cargo.toml`
- Create: `desktop/src-tauri/tauri.conf.json`
- Create: `desktop/src-tauri/build.rs`
- Create: `desktop/src-tauri/src/lib.rs`
- Create: `desktop/src-tauri/src/main.rs`
- Create: `desktop/src-tauri/capabilities/default.json`

### Step 1a: Create `desktop/package.json`

```json
{
  "name": "flint-desktop",
  "version": "0.1.0",
  "private": true,
  "scripts": {
    "tauri": "tauri"
  },
  "dependencies": {
    "@tauri-apps/api": "^2",
    "@tauri-apps/plugin-deep-link": "^2",
    "@tauri-apps/plugin-notification": "^2",
    "@tauri-apps/plugin-global-shortcut": "^2",
    "@tauri-apps/plugin-autostart": "^2",
    "@tauri-apps/plugin-updater": "^2",
    "@tauri-apps/plugin-process": "^2"
  },
  "devDependencies": {
    "@tauri-apps/cli": "^2"
  }
}
```

### Step 1b: Create `desktop/src/index.html`

This is a minimal stub — the WebView actually loads the Phoenix server URL, but Tauri requires a `frontendDist` entry.

```html
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>Flint</title></head>
<body>
<script>
  // In production, this file is never shown — Tauri loads the configured URL.
  // This exists only as a Tauri build requirement.
  window.location.href = "http://localhost:4000";
</script>
</body>
</html>
```

### Step 1c: Create `desktop/src-tauri/build.rs`

```rust
fn main() {
    tauri_build::build()
}
```

### Step 1d: Create `desktop/src-tauri/Cargo.toml`

```toml
[package]
name = "flint-desktop"
version = "0.1.0"
edition = "2021"

[build-dependencies]
tauri-build = { version = "2", features = [] }

[dependencies]
tauri = { version = "2", features = ["tray-icon"] }
tauri-plugin-opener = "2"
tauri-plugin-deep-link = "2"
tauri-plugin-notification = "2"
serde = { version = "1", features = ["derive"] }
serde_json = "1"

[target.'cfg(any(target_os = "macos", windows, target_os = "linux"))'.dependencies]
tauri-plugin-global-shortcut = "2"
tauri-plugin-autostart = "2"
tauri-plugin-updater = "2"
```

### Step 1e: Create `desktop/src-tauri/tauri.conf.json`

```json
{
  "$schema": "https://schema.tauri.app/config/2",
  "productName": "Flint",
  "version": "0.1.0",
  "identifier": "chat.getflint.desktop",
  "build": {
    "devUrl": "http://localhost:4000",
    "frontendDist": "../src"
  },
  "app": {
    "withGlobalTauri": true,
    "windows": [
      {
        "label": "main",
        "title": "Flint",
        "width": 1200,
        "height": 800,
        "minWidth": 800,
        "minHeight": 600,
        "resizable": true,
        "center": true
      }
    ],
    "security": {
      "csp": null
    }
  },
  "bundle": {
    "active": true,
    "targets": "all",
    "icon": [
      "icons/32x32.png",
      "icons/128x128.png",
      "icons/128x128@2x.png",
      "icons/icon.icns",
      "icons/icon.ico"
    ]
  },
  "plugins": {
    "deep-link": {
      "desktop": {
        "schemes": ["flint"]
      }
    }
  }
}
```

### Step 1f: Create `desktop/src-tauri/src/main.rs`

```rust
// Prevents additional console window on Windows in release
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    flint_desktop::run()
}
```

### Step 1g: Create `desktop/src-tauri/src/lib.rs`

Minimal starter — just opens the window. We'll add features in subsequent steps.

```rust
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .run(tauri::generate_context!())
        .expect("error while running Flint");
}
```

### Step 1h: Create `desktop/src-tauri/capabilities/default.json`

```json
{
  "$schema": "../gen/schemas/desktop-schema.json",
  "identifier": "main-capability",
  "description": "Capability for the main window",
  "windows": ["main"],
  "permissions": [
    "core:default",
    "opener:default"
  ]
}
```

### Step 1i: Generate app icons from Flint logo

Run from project root:

```bash
cd desktop && npm install
```

Then generate icons from the Flint favicon SVG. Tauri needs specific icon sizes. Use `rsvg-convert` (already available on this machine):

```bash
mkdir -p desktop/src-tauri/icons
rsvg-convert -w 32 -h 32 priv/static/favicon.svg -o desktop/src-tauri/icons/32x32.png
rsvg-convert -w 128 -h 128 priv/static/favicon.svg -o desktop/src-tauri/icons/128x128.png
rsvg-convert -w 256 -h 256 priv/static/favicon.svg -o desktop/src-tauri/icons/128x128@2x.png
rsvg-convert -w 512 -h 512 priv/static/favicon.svg -o desktop/src-tauri/icons/icon.png
```

For `.icns` (macOS) and `.ico` (Windows), use the PNG and convert:

```bash
# macOS .icns from 512px PNG
mkdir -p /tmp/flint.iconset
rsvg-convert -w 16 -h 16 priv/static/favicon.svg -o /tmp/flint.iconset/icon_16x16.png
rsvg-convert -w 32 -h 32 priv/static/favicon.svg -o /tmp/flint.iconset/icon_16x16@2x.png
rsvg-convert -w 32 -h 32 priv/static/favicon.svg -o /tmp/flint.iconset/icon_32x32.png
rsvg-convert -w 64 -h 64 priv/static/favicon.svg -o /tmp/flint.iconset/icon_32x32@2x.png
rsvg-convert -w 128 -h 128 priv/static/favicon.svg -o /tmp/flint.iconset/icon_128x128.png
rsvg-convert -w 256 -h 256 priv/static/favicon.svg -o /tmp/flint.iconset/icon_128x128@2x.png
rsvg-convert -w 256 -h 256 priv/static/favicon.svg -o /tmp/flint.iconset/icon_256x256.png
rsvg-convert -w 512 -h 512 priv/static/favicon.svg -o /tmp/flint.iconset/icon_256x256@2x.png
rsvg-convert -w 512 -h 512 priv/static/favicon.svg -o /tmp/flint.iconset/icon_512x512.png
rsvg-convert -w 1024 -h 1024 priv/static/favicon.svg -o /tmp/flint.iconset/icon_512x512@2x.png
iconutil -c icns /tmp/flint.iconset -o desktop/src-tauri/icons/icon.icns

# For .ico, use sips or ImageMagick — or just copy the 32x32 PNG as a placeholder
cp desktop/src-tauri/icons/32x32.png desktop/src-tauri/icons/icon.ico
```

### Step 1j: Verify the scaffold builds

```bash
cd desktop && npx tauri build --debug 2>&1 | tail -5
```

Expected: Build completes, produces `Flint.app` in `src-tauri/target/debug/bundle/macos/`.

If the first build takes a while (compiling Rust dependencies), that's normal. Subsequent builds are incremental.

### Step 1k: Verify dev mode connects to Phoenix

Start Phoenix in one terminal:

```bash
cd /Volumes/ExternalData/admin/Developer/Projects/chat_app && source .envrc && mix phx.server
```

In another terminal:

```bash
cd /Volumes/ExternalData/admin/Developer/Projects/chat_app/desktop && npx tauri dev
```

Expected: Flint desktop window opens showing the Flint landing page from localhost:4000.

---

## Step 2: System tray with status menu

Add system tray with Flint spark icon, status submenu, and window management (close minimizes to tray).

**Files:**

- Create: `desktop/src-tauri/src/tray.rs`
- Modify: `desktop/src-tauri/src/lib.rs`
- Create: `desktop/src-tauri/icons/tray-default.png` (22x22 template icon for macOS menu bar)

### Step 2a: Create tray icon

Generate a small tray icon (22x22 for macOS menu bar):

```bash
rsvg-convert -w 44 -h 44 priv/static/favicon.svg -o desktop/src-tauri/icons/tray-default.png
```

### Step 2b: Create `desktop/src-tauri/src/tray.rs`

```rust
use tauri::{
    image::Image,
    menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem},
    tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent},
    AppHandle, Manager,
};

pub fn create_tray(app: &AppHandle) -> tauri::Result<()> {
    let show_i = MenuItem::with_id(app, "show", "Show Flint", true, None::<&str>)?;
    let separator = PredefinedMenuItem::separator(app)?;
    let status_online = CheckMenuItem::with_id(app, "status_online", "Online", true, true, None::<&str>)?;
    let status_idle = CheckMenuItem::with_id(app, "status_idle", "Idle", true, false, None::<&str>)?;
    let status_dnd = CheckMenuItem::with_id(app, "status_dnd", "Do Not Disturb", true, false, None::<&str>)?;
    let separator2 = PredefinedMenuItem::separator(app)?;
    let quit_i = MenuItem::with_id(app, "quit", "Quit Flint", true, None::<&str>)?;

    let menu = Menu::with_items(
        app,
        &[&show_i, &separator, &status_online, &status_idle, &status_dnd, &separator2, &quit_i],
    )?;

    let tray_icon = Image::from_path("icons/tray-default.png")
        .unwrap_or_else(|_| app.default_window_icon().unwrap().clone());

    TrayIconBuilder::new()
        .id("main")
        .icon(tray_icon)
        .tooltip("Flint")
        .menu(&menu)
        .menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id.as_ref() {
            "show" => show_window(app),
            "status_online" | "status_idle" | "status_dnd" => {
                update_status_checks(app, event.id.as_ref());
            }
            "quit" => app.exit(0),
            _ => {}
        })
        .on_tray_icon_event(|tray, event| {
            if let TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            {
                show_window(tray.app_handle());
            }
        })
        .build(app)?;

    Ok(())
}

fn show_window(app: &AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.unminimize();
        let _ = window.show();
        let _ = window.set_focus();
    }
}

fn update_status_checks(app: &AppHandle, selected_id: &str) {
    if let Some(tray) = app.tray_by_id("main") {
        if let Some(menu) = tray.menu() {
            for id in ["status_online", "status_idle", "status_dnd"] {
                if let Some(item) = menu.get(id) {
                    if let Some(check) = item.as_check_menuitem() {
                        let _ = check.set_checked(id == selected_id);
                    }
                }
            }
        }
    }
}
```

### Step 2c: Update `desktop/src-tauri/src/lib.rs`

```rust
mod tray;

use tauri::Manager;

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .setup(|app| {
            #[cfg(desktop)]
            tray::create_tray(app.handle())?;

            // Close to tray: hide window instead of closing app
            let window = app.get_webview_window("main").unwrap();
            window.on_window_event(move |event| {
                if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                    api.prevent_close();
                    if let Some(w) = event
                        .window()
                        .app_handle()
                        .get_webview_window("main")
                    {
                        let _ = w.hide();
                    }
                }
            });

            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Flint");
}
```

Note: The close-to-tray handling via `on_window_event` may need adjustment depending on Tauri v2's exact API surface — the `CloseRequested` event has `api.prevent_close()`. If the method signature differs, check the Tauri v2 docs for `WindowEvent::CloseRequested`.

### Step 2d: Verify tray works

```bash
cd desktop && npx tauri dev
```

Expected: Flint spark icon appears in macOS menu bar. Right-clicking shows menu. Closing the window hides it to tray. Clicking tray icon brings window back.

---

## Step 3: Global push-to-talk hotkey

Register `Cmd+Shift+Space` as global shortcut. On press → emit `ptt-press` to WebView. On release → emit `ptt-release`.

**Files:**

- Create: `desktop/src-tauri/src/hotkeys.rs`
- Modify: `desktop/src-tauri/src/lib.rs`
- Modify: `desktop/src-tauri/capabilities/default.json`

### Step 3a: Create `desktop/src-tauri/src/hotkeys.rs`

```rust
use tauri::{AppHandle, Emitter, Manager};
use tauri_plugin_global_shortcut::{Code, GlobalShortcutExt, Modifiers, Shortcut, ShortcutState};

pub fn register_shortcuts(app: &AppHandle) -> tauri::Result<()> {
    let ptt_shortcut = Shortcut::new(
        Some(Modifiers::META | Modifiers::SHIFT),
        Code::Space,
    );

    app.plugin(
        tauri_plugin_global_shortcut::Builder::new()
            .with_handler(move |app, shortcut, event| {
                if shortcut == &ptt_shortcut {
                    match event.state() {
                        ShortcutState::Pressed => {
                            let _ = app.emit("ptt-press", ());
                        }
                        ShortcutState::Released => {
                            let _ = app.emit("ptt-release", ());
                        }
                    }
                }
            })
            .build(),
    )?;

    app.global_shortcut().register(ptt_shortcut)?;

    Ok(())
}
```

### Step 3b: Update `lib.rs` to register shortcuts

Add to the `setup` closure in `lib.rs`, after tray creation:

```rust
mod hotkeys;
// ... in setup:
#[cfg(desktop)]
hotkeys::register_shortcuts(app.handle())?;
```

### Step 3c: Update capabilities

Add to `permissions` array in `desktop/src-tauri/capabilities/default.json`:

```json
"global-shortcut:allow-is-registered",
"global-shortcut:allow-register",
"global-shortcut:allow-unregister"
```

### Step 3d: Verify shortcut fires events

With `tauri dev` running, open WebView devtools (right-click → Inspect) and run:

```javascript
window.__TAURI__.event.listen('ptt-press', () => console.log('PTT PRESS'));
window.__TAURI__.event.listen('ptt-release', () => console.log('PTT RELEASE'));
```

Press `Cmd+Shift+Space` — should see "PTT PRESS" / "PTT RELEASE" in console.

---

## Step 4: IPC commands (notifications, tray status, badge)

Define Rust commands that the WebView JS can invoke for native integrations.

**Files:**

- Create: `desktop/src-tauri/src/commands.rs`
- Modify: `desktop/src-tauri/src/lib.rs`
- Modify: `desktop/src-tauri/capabilities/default.json`

### Step 4a: Create `desktop/src-tauri/src/commands.rs`

```rust
use tauri::AppHandle;
use tauri_plugin_notification::NotificationExt;

#[tauri::command]
pub fn send_notification(app: AppHandle, title: String, body: String) -> Result<(), String> {
    app.notification()
        .builder()
        .title(&title)
        .body(&body)
        .show()
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn update_tray_tooltip(app: AppHandle, tooltip: String) -> Result<(), String> {
    if let Some(tray) = app.tray_by_id("main") {
        tray.set_tooltip(Some(&tooltip)).map_err(|e| e.to_string())
    } else {
        Err("tray not found".to_string())
    }
}

#[cfg(target_os = "macos")]
#[tauri::command]
pub fn set_badge_count(app: AppHandle, count: u32) -> Result<(), String> {
    let badge = if count > 0 {
        Some(count.to_string())
    } else {
        None
    };
    app.set_badge_label(badge).map_err(|e| e.to_string())
}

#[cfg(not(target_os = "macos"))]
#[tauri::command]
pub fn set_badge_count(_app: AppHandle, _count: u32) -> Result<(), String> {
    Ok(())
}
```

### Step 4b: Register commands and notification plugin in `lib.rs`

Add to `lib.rs`:

```rust
mod commands;

// Add plugin registration:
.plugin(tauri_plugin_notification::init())

// Add invoke handler:
.invoke_handler(tauri::generate_handler![
    commands::send_notification,
    commands::update_tray_tooltip,
    commands::set_badge_count,
])
```

### Step 4c: Update capabilities

Add to permissions:

```json
"notification:default"
```

### Step 4d: Verify commands work

In WebView devtools:

```javascript
await window.__TAURI__.core.invoke('send_notification', { title: 'Test', body: 'Hello from Flint!' });
```

Expected: Native macOS notification appears.

---

## Step 5: Deep link handling (`flint://`)

Register the `flint://` URL scheme and navigate the WebView when invoked.

**Files:**

- Modify: `desktop/src-tauri/src/lib.rs`
- Modify: `desktop/src-tauri/capabilities/default.json`

### Step 5a: Add deep link plugin and handler in `lib.rs`

Add to the `setup` closure:

```rust
.plugin(tauri_plugin_deep_link::init())

// In setup:
#[cfg(desktop)]
{
    use tauri_plugin_deep_link::DeepLinkExt;

    // Handle deep link if app was launched via one
    if let Ok(Some(urls)) = app.deep_link().get_current() {
        for url in urls {
            handle_deep_link(app.handle(), &url.to_string());
        }
    }

    // Handle deep links when app is already running
    let handle = app.handle().clone();
    app.deep_link().on_open_url(move |event| {
        for url in event.urls() {
            handle_deep_link(&handle, &url.to_string());
        }
    });
}
```

Add the handler function to `lib.rs`:

```rust
fn handle_deep_link(app: &AppHandle, url: &str) {
    // Parse flint://invite/CODE → /invite/CODE
    // Parse flint://chat/servers/1 → /chat/servers/1
    if let Some(path) = url.strip_prefix("flint://") {
        let nav_path = format!("/{}", path);
        if let Some(window) = app.get_webview_window("main") {
            let _ = window.show();
            let _ = window.set_focus();
            let _ = window.eval(&format!(
                "window.location.href = '{}';",
                nav_path.replace('\'', "\\'")
            ));
        }
    }
}
```

### Step 5b: Update capabilities

Add to permissions:

```json
"deep-link:default"
```

### Step 5c: Verify deep links work

After building (`npx tauri build --debug`), test:

```bash
open "flint://invite/testcode"
```

Expected: Flint window comes to front, navigates to `/invite/testcode`.

---

## Step 6: Auto-launch on startup

Add the autostart plugin so Flint can launch on system boot.

**Files:**

- Modify: `desktop/src-tauri/src/lib.rs`
- Modify: `desktop/src-tauri/src/tray.rs`
- Modify: `desktop/src-tauri/capabilities/default.json`

### Step 6a: Register autostart plugin in `lib.rs`

Add to the `setup` closure:

```rust
#[cfg(desktop)]
{
    use tauri_plugin_autostart::MacosLauncher;
    app.handle().plugin(tauri_plugin_autostart::init(
        MacosLauncher::LaunchAgent,
        None,
    ))?;
}
```

### Step 6b: Add auto-launch toggle to tray menu in `tray.rs`

Add a `CheckMenuItem` for "Launch on Startup" in the tray menu, between the status items and Quit. Read the current state from the autostart manager on creation. Toggle it on click.

In the `create_tray` function, after the status items:

```rust
use tauri_plugin_autostart::ManagerExt;

let autolaunch = app.autolaunch();
let is_enabled = autolaunch.is_enabled().unwrap_or(false);
let autostart_i = CheckMenuItem::with_id(
    app, "autostart", "Launch on Startup", true, is_enabled, None::<&str>,
)?;
```

Add it to the menu, and handle the click in `on_menu_event`:

```rust
"autostart" => {
    if let Some(tray) = app.tray_by_id("main") {
        if let Some(menu) = tray.menu() {
            if let Some(item) = menu.get("autostart") {
                if let Some(check) = item.as_check_menuitem() {
                    let autolaunch = app.autolaunch();
                    if check.is_checked().unwrap_or(false) {
                        let _ = autolaunch.enable();
                    } else {
                        let _ = autolaunch.disable();
                    }
                }
            }
        }
    }
}
```

### Step 6c: Update capabilities

Add to permissions:

```json
"autostart:allow-enable",
"autostart:allow-disable",
"autostart:allow-is-enabled"
```

### Step 6d: Verify autostart

Toggle "Launch on Startup" in tray menu. Check:

```bash
launchctl list | grep flint
```

Should show/hide the launch agent.

---

## Step 7: Auto-update via GitHub Releases

Add the updater plugin. For MVP, check on launch and show a notification if an update is available.

**Files:**

- Modify: `desktop/src-tauri/src/lib.rs`
- Modify: `desktop/src-tauri/tauri.conf.json`
- Modify: `desktop/src-tauri/capabilities/default.json`

### Step 7a: Generate signing keys

```bash
cd desktop && npx tauri signer generate -- -w ~/.tauri/flint.key
```

This outputs a public key. Copy it for the next step.

### Step 7b: Update `tauri.conf.json` with updater config

Add to `bundle`:

```json
"createUpdaterArtifacts": true
```

Add to `plugins`:

```json
"updater": {
  "pubkey": "PASTE_PUBLIC_KEY_HERE",
  "endpoints": [
    "https://github.com/YOUR_USER/YOUR_REPO/releases/latest/download/latest.json"
  ]
}
```

(Replace the endpoint with the actual GitHub repo when available. For local dev, this is a no-op.)

### Step 7c: Register updater plugin in `lib.rs`

Add to the `setup` closure:

```rust
#[cfg(desktop)]
app.handle()
    .plugin(tauri_plugin_updater::Builder::new().build())?;
```

### Step 7d: Add "Check for Updates" to tray menu

In `tray.rs`, add a menu item:

```rust
let update_i = MenuItem::with_id(app, "check_update", "Check for Updates...", true, None::<&str>)?;
```

Handle the click by emitting an event to the WebView (the bridge JS will handle the actual update flow):

```rust
"check_update" => {
    let _ = app.emit("check-for-updates", ());
}
```

### Step 7e: Update capabilities

Add to permissions:

```json
"updater:default"
```

---

## Step 8: Desktop bridge (JS integration layer)

Create the JavaScript bridge that detects the Tauri desktop context and wires native features into the existing Phoenix LiveView hooks.

**Files:**

- Create: `assets/js/desktop-bridge.js`
- Modify: `assets/js/app.js`

### Step 8a: Create `assets/js/desktop-bridge.js`

```javascript
// Desktop bridge — detects Tauri context and wires native integrations.
// Only activates when running inside the Tauri desktop shell.

const isDesktop = !!window.__TAURI__;

if (isDesktop) {
  initDesktopBridge();
}

async function initDesktopBridge() {
  const { listen } = await import("@tauri-apps/api/event");
  const { invoke } = await import("@tauri-apps/api/core");

  console.log("[Flint Desktop] Bridge active");

  // ── 1. Native notifications ──
  // Monkey-patch the Notification constructor so the existing BrowserNotify
  // hook transparently routes to native OS notifications.
  const OriginalNotification = window.Notification;
  window.Notification = class FlintNotification {
    static get permission() {
      return "granted"; // Always granted in desktop context
    }
    static requestPermission() {
      return Promise.resolve("granted");
    }
    constructor(title, options = {}) {
      invoke("send_notification", {
        title: title,
        body: options.body || "",
      }).catch((err) => console.warn("[Flint Desktop] notification error:", err));

      // Support onclick by bringing window to front
      this._onclick = null;
    }
    set onclick(fn) {
      this._onclick = fn;
    }
    get onclick() {
      return this._onclick;
    }
    close() {}
  };

  // ── 2. Push-to-talk relay ──
  // Listen for PTT events from Tauri global shortcut and relay to VoiceChat hook.
  // The VoiceChat hook exposes setMuted via window.__flintVoice (set up in Step 9).
  let pttActive = false;
  let wasMutedBeforePTT = true;

  await listen("ptt-press", () => {
    if (window.__flintVoice && !pttActive) {
      wasMutedBeforePTT = window.__flintVoice.isMuted();
      if (wasMutedBeforePTT) {
        window.__flintVoice.setMuted(false);
        pttActive = true;
      }
    }
  });

  await listen("ptt-release", () => {
    if (window.__flintVoice && pttActive) {
      window.__flintVoice.setMuted(true);
      pttActive = false;
    }
  });

  // ── 3. Deep link navigation ──
  await listen("deep-link-navigate", (event) => {
    const path = event.payload;
    if (path && typeof path === "string") {
      window.location.href = path;
    }
  });

  // ── 4. Update check handler ──
  await listen("check-for-updates", async () => {
    try {
      const { check } = await import("@tauri-apps/plugin-updater");
      const { relaunch } = await import("@tauri-apps/plugin-process");
      const update = await check();
      if (update) {
        const confirmed = confirm(
          `Flint ${update.version} is available. Restart to update?`
        );
        if (confirmed) {
          await update.downloadAndInstall();
          await relaunch();
        }
      } else {
        invoke("send_notification", {
          title: "Flint",
          body: "You're on the latest version.",
        });
      }
    } catch (err) {
      console.warn("[Flint Desktop] Update check failed:", err);
    }
  });

  // ── 5. Badge count sync ──
  // Observe unread count changes from the DOM and update dock badge.
  // The unread badges are rendered by LiveView — we watch for mutations.
  const badgeObserver = new MutationObserver(() => {
    const badges = document.querySelectorAll(
      '[class*="bg-red-500"][class*="rounded-full"]'
    );
    let totalMentions = 0;
    badges.forEach((el) => {
      const num = parseInt(el.textContent, 10);
      if (!isNaN(num)) totalMentions += num;
    });
    invoke("set_badge_count", { count: totalMentions }).catch(() => {});
  });

  // Start observing once the app is loaded
  const startObserving = () => {
    const sidebar = document.getElementById("sidebar-drawer");
    if (sidebar) {
      badgeObserver.observe(sidebar, {
        childList: true,
        subtree: true,
        characterData: true,
      });
    }
  };

  // Retry until sidebar exists (LiveView mounts asynchronously)
  const waitForSidebar = setInterval(() => {
    if (document.getElementById("sidebar-drawer")) {
      startObserving();
      clearInterval(waitForSidebar);
    }
  }, 1000);

  // Clean up after 30s if sidebar never appears (e.g., landing page)
  setTimeout(() => clearInterval(waitForSidebar), 30000);
}

export { isDesktop };
```

### Step 8b: Import bridge in `assets/js/app.js`

Add this import near the top of `app.js`, after the existing imports:

```javascript
import "./desktop-bridge"
```

---

## Step 9: Expose VoiceChat hook interface for PTT

The desktop bridge needs to call `setMuted()` on the VoiceChat hook. Expose a minimal interface on `window.__flintVoice`.

**Files:**

- Modify: `lib/chat_app_web/live/chat_live.html.heex` (VoiceChat hook script block)

### Step 9a: Add `window.__flintVoice` to VoiceChat hook

In the VoiceChat hook's `mounted()` callback, after `this.setMuted` is defined, add:

```javascript
// Expose for desktop bridge PTT
window.__flintVoice = {
  setMuted: (muted) => this.setMuted(muted),
  isMuted: () => {
    if (this.localStream) {
      const track = this.localStream.getAudioTracks()[0];
      return track ? !track.enabled : true;
    }
    return true;
  },
};
```

In the `destroyed()` callback, clean up:

```javascript
delete window.__flintVoice;
```

---

## Step 10: Update roadmap and verify

**Files:**

- Modify: `docs/ROADMAP.md`

### Step 10a: Update roadmap Phase 23 as DONE

Mark all Phase 23 items as complete with `[x]` and update the deep link scheme to `flint://`.

### Step 10b: Run Phoenix tests to confirm no regressions

```bash
source .envrc && mix test
```

Expected: All tests pass. The desktop bridge JS is a no-op when `window.__TAURI__` is absent, so it doesn't affect browser/test behavior.

### Step 10c: Run Tauri build to confirm it compiles

```bash
cd desktop && npx tauri build --debug 2>&1 | tail -5
```

Expected: Produces `Flint.app` bundle.

### Step 10d: Manual verification checklist

1. Start Phoenix server, then `npx tauri dev`
2. Flint window opens with landing page or chat UI
3. Tray icon visible in macOS menu bar
4. Close window → hides to tray, doesn't quit
5. Click tray icon → window reappears
6. Tray menu shows status options and "Launch on Startup"
7. Press `Cmd+Shift+Space` while in voice → unmutes / re-mutes on release
8. Receive a message in another channel → native notification appears
9. Click notification → window comes to front
10. `open "flint://invite/testcode"` → navigates to invite page

---

## Execution Order Summary

| Step | Component | Depends On |
|------|-----------|------------|
| 1 | Scaffold Tauri project | Nothing |
| 2 | System tray | Step 1 |
| 3 | Global push-to-talk | Step 1 |
| 4 | IPC commands (notifications, badge) | Step 1 |
| 5 | Deep link handling | Step 1 |
| 6 | Auto-launch | Step 2 (tray menu) |
| 7 | Auto-update | Step 2 (tray menu) |
| 8 | Desktop bridge JS | Steps 3, 4, 5, 7 |
| 9 | VoiceChat hook PTT interface | Step 8 |
| 10 | Verify and update roadmap | All |

Steps 2-5 can be done in parallel after Step 1. Steps 6-7 depend on Step 2 (tray menu). Step 8 integrates everything. Step 9 is a small change. Step 10 is final verification.
