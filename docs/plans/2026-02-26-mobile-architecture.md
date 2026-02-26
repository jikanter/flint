# Mobile Architecture: Flint Native Apps

**Date:** 2026-02-26
**Status:** Architecture Specification
**Author:** Mobile Architect

---

## 1. Framework Decision

### Candidates Evaluated

| Framework | Approach | Key Trade-offs |
|-----------|----------|---------------|
| **Tauri 2 Mobile** | Rust + WebView (WKWebView / Android WebView) | Native Rust backend, full code reuse with desktop |
| **Capacitor** | Web app + native bridge, separate native projects | Fast to ship, but adds a second plugin ecosystem and a third build surface |
| **Flutter** | Dart + Skia/Impeller rendering, custom UI | Maximum native fidelity, but requires a complete parallel UI implementation |
| **React Native** | JS + native components via JSI | Good ecosystem, but requires rewriting all Phoenix LiveView UI in React |

### Decision: Tauri 2 Mobile

**Recommendation: Tauri 2 Mobile.** The primary justification is radical code reuse across the entire application stack.

#### Justification

**1. Shared Rust backend with desktop.**
The desktop app at `/desktop/src-tauri/` already contains production Rust code for deep links, notifications, and the IPC bridge. Tauri 2 mobile targets (`aarch64-apple-ios`, `aarch64-linux-android`) compile the same Rust crate. The plugin API is identical across platforms — `tauri-plugin-notification`, `tauri-plugin-deep-link`, and `tauri-plugin-fs` accept the same Rust call sites regardless of whether they dispatch to APNs, FCM, iOS URL Schemes, or Android App Links at the platform layer.

**2. Single codebase for desktop and mobile.**
The existing `lib.rs` entry point already uses `#[cfg_attr(mobile, tauri::mobile_entry_point)]`, demonstrating that Tauri 2's compile-time cfg flags are designed exactly for this unified pattern. Desktop-specific features (system tray, global shortcuts, auto-update) are gated on `#[cfg(desktop)]`; mobile-specific features (haptics, biometric auth, background audio) will be gated on `#[cfg(mobile)]`. No separate repository, no divergent codebases.

**3. Existing bridge patterns carry over directly.**
`desktop-bridge.js` already demonstrates the `window.__TAURI__` detection pattern. The mobile bridge will follow the identical pattern: detect `window.__TAURI__`, detect platform (`window.__TAURI_INTERNALS__.metadata.currentWindow` or a custom capability flag), and activate mobile-specific behaviors. The Phoenix LiveView UI has already been made mobile-responsive (drawer sidebars, SwipeNav hook, safe-area-inset padding) — this work is immediately available inside the mobile WebView with no modification.

**4. Phoenix LiveView is the UI.** All product logic, routing, real-time PubSub, and component trees live in Elixir/LiveView and render as HTML/CSS. Tauri mobile is purely a native host for that existing UI. Choosing Flutter or React Native would require rewriting the entire UI layer — a months-long effort for zero product improvement.

**5. WebRTC voice/video works inside WKWebView and Android WebView.** The existing ~450-line VoiceChat JS hook using WebRTC APIs and RNNoise WASM is fully supported in both mobile WebView engines. No changes to the SFU or signaling layer are required.

#### Against Capacitor

Capacitor was the prior plan in the infrastructure design document. That was written before Tauri 2 mobile matured and before the desktop app was built. Capacitor would introduce a second plugin ecosystem (Capacitor plugins vs. Tauri plugins), duplicate the native project surface (Capacitor Android + iOS projects alongside the desktop Tauri project), and lose the shared Rust workspace benefit. Now that Tauri 2 mobile is production-ready and the desktop Rust codebase exists, Capacitor has no remaining advantage.

#### Against Flutter

Flutter requires rewriting the entire product UI in Dart + Flutter widgets. The Phoenix LiveView UI is the product. This is not a viable path without a multi-person team and a 3-6 month timeline for UI parity with no new features. Flutter native remains a long-term option if the Tauri WebView approach encounters hard platform limitations (e.g., background audio restrictions, app store rejection due to WebView performance), but it is not the correct first move.

---

## 2. Project Structure

### Directory Layout

```
chat_app/
├── desktop/                        # Existing Tauri v2 desktop app (unchanged)
│   └── src-tauri/
│       ├── Cargo.toml              # [package] name = "flint-desktop"
│       └── src/
│           ├── lib.rs
│           ├── commands.rs
│           ├── hotkeys.rs
│           └── tray.rs
│
├── mobile/                         # NEW: Tauri v2 mobile app
│   ├── src-tauri/
│   │   ├── Cargo.toml              # [package] name = "flint-mobile"
│   │   ├── tauri.conf.json         # Mobile app config
│   │   ├── gen/                    # Tauri-generated Xcode/Gradle projects
│   │   │   ├── apple/              # Xcode project (do not hand-edit)
│   │   │   │   ├── flint-mobile.xcodeproj
│   │   │   │   ├── flint-mobile/
│   │   │   │   │   ├── Info.plist
│   │   │   │   │   └── Assets.xcassets/
│   │   │   │   └── Podfile
│   │   │   └── android/            # Gradle project (do not hand-edit)
│   │   │       ├── build.gradle
│   │   │       └── app/
│   │   │           ├── src/main/
│   │   │           │   ├── AndroidManifest.xml
│   │   │           │   └── res/
│   │   │           └── build.gradle
│   │   ├── capabilities/
│   │   │   └── mobile.json         # Mobile permission grants
│   │   ├── icons/                  # iOS/Android icon sets
│   │   │   ├── ios/                # Required iOS sizes (20px–1024px)
│   │   │   └── android/            # mipmap-* directories
│   │   └── src/
│   │       ├── lib.rs              # Mobile entry point + plugin registration
│   │       ├── commands.rs         # Mobile-specific IPC commands
│   │       └── notifications.rs    # APNs/FCM token registration
│   └── src/
│       └── index.html              # Minimal redirect stub (same as desktop)
│
├── shared/                         # NEW: Shared Rust crate (workspace member)
│   └── flint-core/
│       ├── Cargo.toml              # [package] name = "flint-core"
│       └── src/
│           ├── lib.rs
│           ├── deep_link.rs        # Shared deep link validation logic
│           └── commands.rs         # Shared IPC command implementations
│
├── Cargo.toml                      # NEW: Workspace root
│
├── assets/
│   └── js/
│       ├── desktop-bridge.js       # Existing desktop bridge (unchanged)
│       └── mobile-bridge.js        # NEW: Mobile-specific bridge
│
└── ...                             # Phoenix app (unchanged)
```

### Workspace Cargo.toml

```toml
# /Cargo.toml  (workspace root — NEW)
[workspace]
resolver = "2"
members = [
    "desktop/src-tauri",
    "mobile/src-tauri",
    "shared/flint-core",
]
```

### Mobile Cargo.toml

```toml
# /mobile/src-tauri/Cargo.toml
[package]
name = "flint-mobile"
version = "0.1.0"
edition = "2021"

[build-dependencies]
tauri-build = { version = "2", features = [] }

[dependencies]
flint-core = { path = "../../shared/flint-core" }
tauri = { version = "2", features = [] }
tauri-plugin-deep-link = "2"
tauri-plugin-notification = "2"
tauri-plugin-haptics = "2"
tauri-plugin-biometric = "2"
tauri-plugin-camera = "2"
tauri-plugin-fs = "2"
tauri-plugin-share = "2"
serde = { version = "1", features = ["derive"] }
serde_json = "1"
log = "0.4"

[target.'cfg(target_os = "ios")'.dependencies]
# iOS-specific: background audio session management
# handled via Tauri iOS plugin hooks (Swift code in gen/apple/)

[target.'cfg(target_os = "android")'.dependencies]
# Android-specific: foreground service for background audio
# handled via Tauri Android plugin hooks (Kotlin code in gen/android/)
```

---

## 3. WebView Strategy

### Rendering Model

The Phoenix LiveView application renders inside the platform's native WebView:
- **iOS:** WKWebView (Safari engine, same as Safari browser on device)
- **Android:** WebView (Chromium-based, same engine as Chrome)

Both engines fully support:
- Phoenix LiveView WebSocket connections and morphdom patching
- WebRTC `getUserMedia` (microphone, camera) and `RTCPeerConnection`
- WASM (AudioWorklet + RNNoise WASM for noise suppression)
- CSS custom properties, `safe-area-inset-*`, viewport units
- `requestAnimationFrame`, `IntersectionObserver`, `MutationObserver`

The existing mobile-responsive UI (drawer sidebars, touch-friendly tap targets, SwipeNav hook, safe-area-inset padding) renders correctly in both WebViews without modification.

### Session Management and Cookie Handling

Phoenix uses cookie-based sessions (HTTP-only, SameSite=Lax, Secure in production). The key configuration difference from desktop:

**Desktop:** WebView points to `http://localhost:4000` in dev, `https://app.flint.cx` in production. Cookies set by the Phoenix app are stored in the WKWebView/WebView cookie jar and sent on every subsequent request automatically.

**Mobile:** The WebView points exclusively to `https://app.flint.cx` (no localhost). The native WebView cookie jar persists across app restarts on both iOS (WKWebSiteDataStore) and Android (CookieManager). The Phoenix session cookie (default: `_chat_app_key`) persists without any special handling — the user stays logged in until the session expires or they explicitly log out.

**Auth flow in the mobile WebView:**
1. App launches → WebView loads `https://app.flint.cx`
2. Phoenix checks session cookie:
   - Valid session: redirect to `/chat` (existing `signed_in_path` logic)
   - No session: render landing page at `/` (unauthenticated user sees landing page as documented in memory)
3. Magic link auth: user enters email → Phoenix sends email with `flint://magic-link/TOKEN` deep link → tapping the link opens the mobile app → deep link handler navigates WebView to `/users/log-in/TOKEN` → session established
4. Subsequent launches: cookie present → directly to `/chat`

**Cookie security on mobile:**
- The `Secure` flag requires HTTPS — the mobile app always hits production `https://app.flint.cx`, so this is satisfied
- `HttpOnly` prevents JS from reading session cookies — unchanged
- `SameSite=Lax` allows the cookie to be sent on top-level navigations from deep links

### Deep Link Routing

The mobile app registers `flint://` as an iOS URL Scheme (in `gen/apple/flint-mobile/Info.plist`) and as an Android App Link (in `gen/android/app/src/main/AndroidManifest.xml`). Tauri 2's `tauri-plugin-deep-link` generates these registrations automatically from `tauri.conf.json`.

The same `handle_deep_link` Rust function from the desktop's `lib.rs` will be extracted to `shared/flint-core/src/deep_link.rs` and called by both the desktop and mobile entry points. The allowlist and path traversal protection are shared:

```rust
// shared/flint-core/src/deep_link.rs
pub fn handle_deep_link(app: &tauri::AppHandle, url: &str) {
    if let Some(path) = url.strip_prefix("flint://") {
        let allowed_prefixes = ["invite/", "chat/", "dm/", "users/", "magic-link/"];
        let is_allowed = allowed_prefixes.iter().any(|p| path.starts_with(p));
        if !is_allowed || path.contains("..") {
            log::warn!("Rejected deep link: {}", url);
            return;
        }
        let nav_path = format!("/{}", path);
        if let Some(window) = app.get_webview_window("main") {
            let _ = window.eval(&format!(
                "window.location.href = '{}';",
                nav_path.replace('\'', "\\'")
            ));
        }
    }
}
```

Mobile adds one additional deep link route not present in desktop:
- `flint://magic-link/TOKEN` — used in magic link emails when the mobile app is installed; navigates to `/users/log-in/TOKEN` to establish the session

### Mobile tauri.conf.json

```json
{
  "$schema": "https://schema.tauri.app/config/2",
  "productName": "Flint",
  "version": "1.0.0",
  "identifier": "chat.getflint.app",
  "build": {
    "devUrl": "https://app.flint.cx",
    "frontendDist": "../src"
  },
  "app": {
    "withGlobalTauri": true,
    "security": {
      "csp": "default-src 'self' https://app.flint.cx; script-src 'self' 'unsafe-eval' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; connect-src 'self' wss://app.flint.cx https://app.flint.cx; media-src 'self' blob:; font-src 'self' https://app.flint.cx; worker-src 'self' blob:"
    }
  },
  "bundle": {
    "active": true,
    "icon": [
      "icons/ios/AppIcon.appiconset",
      "icons/android"
    ]
  },
  "plugins": {
    "deep-link": {
      "mobile": {
        "ios": {
          "scheme": "flint",
          "host": "app.flint.cx",
          "pathPrefix": ["/*"]
        },
        "android": {
          "scheme": "flint",
          "host": "app.flint.cx"
        }
      }
    }
  }
}
```

---

## 4. Native Plugin Architecture

### 4.1 Push Notifications (APNs / FCM)

**Plugin:** `tauri-plugin-notification` (same plugin as desktop, mobile targets route to APNs/FCM)

**Architecture:**

```
Phoenix Server
    │ push notification triggered (new message, mention, DM)
    │
    ▼
Flint.Push.Worker (Oban job)
    │
    ├── APNs HTTP/2 → flint-mobile iOS (via ex_apns or pigeon library)
    └── FCM HTTP v1 → flint-mobile Android (via pigeon library)
                          │
                          ▼
              OS Notification Center
                          │
                          ▼
              User taps notification
                          │
                          ▼
              flint:// deep link with
              channel/DM context
                          │
                          ▼
              Mobile app opens → navigates to channel
```

**Device token registration flow:**
1. App launches → `mobile-bridge.js` detects `window.__TAURI__` + mobile platform flag
2. Bridge calls `invoke("register_push_token")` (Rust command)
3. Rust calls `tauri-plugin-notification` to request APNs/FCM token
4. Token returned to Rust → Rust calls Phoenix API endpoint `POST /api/push-tokens` with token + platform
5. Phoenix stores token in `push_tokens` table (new table: `user_id`, `token`, `platform`, `inserted_at`)
6. On logout: `invoke("unregister_push_token")` → Phoenix deletes the token row

**Rust command:**
```rust
// mobile/src-tauri/src/notifications.rs
#[tauri::command]
pub async fn register_push_token(app: AppHandle) -> Result<String, String> {
    // tauri-plugin-notification mobile implementation handles
    // requestAuthorization on iOS and channel registration on Android
    let token = app.notification()
        .request_push_token()
        .await
        .map_err(|e| e.to_string())?;
    Ok(token)
}
```

**Phoenix push worker:**
```elixir
# lib/chat_app/push/worker.ex
defmodule ChatApp.Push.Worker do
  use Oban.Worker, queue: :push

  @impl true
  def perform(%Oban.Job{args: %{"user_id" => user_id, "title" => title, "body" => body, "data" => data}}) do
    tokens = Push.get_tokens_for_user(user_id)
    Enum.each(tokens, fn token ->
      case token.platform do
        "ios"     -> Push.APNs.send(token.token, title, body, data)
        "android" -> Push.FCM.send(token.token, title, body, data)
      end
    end)
    :ok
  end
end
```

### 4.2 Camera and Microphone Permissions

**Plugin:** `tauri-plugin-camera`

Mobile apps must explicitly declare and request hardware permissions before using them. The Tauri plugin bridges the gap between the WebView's `navigator.mediaDevices.getUserMedia()` call and the OS permission dialog.

**iOS declarations (Info.plist — in `gen/apple/flint-mobile/Info.plist`):**
```xml
<key>NSCameraUsageDescription</key>
<string>Flint uses your camera for video calls in voice channels.</string>
<key>NSMicrophoneUsageDescription</key>
<string>Flint uses your microphone for voice and video channels.</string>
```

**Android declarations (AndroidManifest.xml):**
```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
```

**Permission check flow:**
- `mobile-bridge.js` intercepts `navigator.mediaDevices.getUserMedia` calls
- Before calling through, invokes `check_media_permission` Rust command
- If permission is `not_determined` (iOS) or `not_granted` (Android): calls `invoke("request_media_permission", { type: "camera" | "microphone" })`
- Rust calls `tauri-plugin-camera` which triggers the OS permission dialog
- On denial: bridge shows a Flint-branded in-app prompt explaining how to enable in Settings, rather than letting the WebRTC stack silently fail

### 4.3 Background Audio (Voice Channels While App Is Backgrounded)

This is the most platform-specific requirement and requires native code beyond the Tauri plugin layer.

**iOS — Audio Session and Background Modes:**

iOS terminates audio when an app is backgrounded unless it declares background audio capability and configures an AVAudioSession. This requires Swift code in the generated Xcode project.

Tauri 2 iOS plugins support Swift injection points. A custom iOS plugin will:
1. Activate `AVAudioSession` with category `.playAndRecord` and mode `.voiceChat` when voice channel is joined
2. Configure background modes: `audio` in `Info.plist`
3. Observe `UIApplication.didEnterBackgroundNotification` and keep the audio session active
4. When voice channel is left (WebView sends `invoke("deactivate_audio_session")`), deactivate the session

```swift
// mobile/src-tauri/gen/apple/flint-mobile/AudioSessionPlugin.swift
import AVFoundation
import UIKit

class AudioSessionPlugin {
    static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,
                                mode: .voiceChat,
                                options: [.allowBluetooth, .defaultToSpeaker])
        try session.setActive(true)
    }

    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}
```

`Info.plist` background mode:
```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
    <string>voip</string>
</array>
```

**Android — Foreground Service:**

Android requires a foreground service with a persistent notification to keep audio processing alive when the app is backgrounded. This is standard practice for voice apps (WhatsApp, Discord, Telegram all use this pattern).

```xml
<!-- AndroidManifest.xml additions -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />

<service
    android:name=".FlintVoiceService"
    android:foregroundServiceType="microphone"
    android:exported="false" />
```

The `FlintVoiceService` Kotlin class shows a notification ("Flint — Voice channel active | Tap to return") and keeps the WebView alive. It is started via a Tauri command `invoke("start_voice_service")` when the user joins a voice channel, and stopped via `invoke("stop_voice_service")` when they leave.

**Bridge coordination:**
```javascript
// mobile-bridge.js — voice channel lifecycle hooks
window.addEventListener("flint:voice-joined", () => {
  if (isMobile) {
    invoke("activate_audio_session");  // iOS: AVAudioSession
    invoke("start_voice_service");     // Android: ForegroundService
  }
});

window.addEventListener("flint:voice-left", () => {
  if (isMobile) {
    invoke("deactivate_audio_session");
    invoke("stop_voice_service");
  }
});
```

The existing VoiceChat JS hook already dispatches these events when joining/leaving; the mobile bridge listens for them.

### 4.4 Haptic Feedback

**Plugin:** `tauri-plugin-haptics`

Haptics provide tactile confirmation of key interactions, improving the perceived native quality of the app.

**Usage points:**

| Interaction | Haptic Pattern |
|-------------|---------------|
| Send message | Light impact (`HapticsImpactStyle.Light`) |
| Receive @mention | Medium impact (`HapticsImpactStyle.Medium`) |
| Join voice channel | Success notification (`HapticsNotificationType.Success`) |
| Mute toggle | Soft selection feedback |
| Long-press on message (context menu) | Medium impact |
| Swipe navigation between channels | Selection feedback |

**Bridge integration:**
```javascript
// mobile-bridge.js
function haptic(type) {
  if (!isMobile) return;
  invoke("haptic_feedback", { type }).catch(() => {});
}

// Hook into existing LiveView push events
window.addEventListener("phx:message-sent", () => haptic("light"));
window.addEventListener("phx:mention-received", () => haptic("medium"));
window.addEventListener("phx:voice-joined", () => haptic("success"));
```

**Rust command:**
```rust
// mobile/src-tauri/src/commands.rs
#[tauri::command]
pub fn haptic_feedback(app: AppHandle, feedback_type: String) -> Result<(), String> {
    use tauri_plugin_haptics::{HapticsExt, ImpactFeedbackStyle, NotificationFeedbackType};
    match feedback_type.as_str() {
        "light"   => app.haptics().impact_feedback(ImpactFeedbackStyle::Light),
        "medium"  => app.haptics().impact_feedback(ImpactFeedbackStyle::Medium),
        "success" => app.haptics().notification_feedback(NotificationFeedbackType::Success),
        "selection" => app.haptics().selection_feedback(),
        _ => Ok(()),
    }.map_err(|e| e.to_string())
}
```

### 4.5 Biometric Authentication (FaceID / TouchID / Fingerprint)

**Plugin:** `tauri-plugin-biometric`

Biometric auth is used as an app-level lock screen — not as a replacement for the Phoenix session, but as a local unlock when the app resumes from background. This prevents shoulder surfing and unauthorized access when a user's phone is picked up while the app is already authenticated.

**iOS declarations:**
```xml
<key>NSFaceIDUsageDescription</key>
<string>Flint uses Face ID to protect your conversations when you return to the app.</string>
```

**Flow:**
1. User enables biometric lock in Flint settings (persisted via `invoke("set_biometric_lock", { enabled: true })`)
2. Tauri stores the preference in secure local storage (iOS Keychain via `tauri-plugin-store` with encryption, Android Keystore)
3. On `applicationDidBecomeActive` (iOS) / `onResume` (Android), if biometric lock is enabled and app has been backgrounded for more than 60 seconds:
   - Native overlay covers the WebView
   - `tauri-plugin-biometric` prompts FaceID/TouchID
   - On success: overlay removed, user sees their chat
   - On failure/cancel: show PIN fallback (implemented as a minimal LiveView page served from the Phoenix app at `/mobile/unlock`)

**Rust command:**
```rust
#[tauri::command]
pub async fn authenticate_biometric(app: AppHandle) -> Result<bool, String> {
    use tauri_plugin_biometric::{BiometricExt, AuthOptions};
    let result = app.biometric()
        .authenticate(AuthOptions {
            reason: "Unlock Flint".to_string(),
            ..Default::default()
        })
        .await;
    Ok(result.is_ok())
}
```

### 4.6 Share Sheet Integration

**Plugin:** `tauri-plugin-share`

Allows users to share invite links, channel links, and content from within Flint using the native OS share sheet.

**Share targets:**

| Share Action | Content |
|-------------|---------|
| Share invite link | `flint://invite/{CODE}` + `https://app.flint.cx/invite/{CODE}` fallback |
| Share message | Text content of the message |
| Share image attachment | Native image share (bypasses URL, shares the raw image file) |

**Bridge integration:**
```javascript
// Activated by existing share buttons in the UI
window.addEventListener("flint:share-invite", (e) => {
  if (isMobile) {
    invoke("share", {
      title: `Join ${e.detail.serverName} on Flint`,
      text: `Join my Flint community: https://app.flint.cx/invite/${e.detail.code}`,
      url: `flint://invite/${e.detail.code}`,
    });
  } else {
    navigator.clipboard.writeText(`https://app.flint.cx/invite/${e.detail.code}`);
  }
});
```

### 4.7 File Picker (Photo Library Access)

**Plugin:** `tauri-plugin-fs` + `tauri-plugin-camera` (for direct capture)

The Phoenix app currently uses LiveView's file upload component (`live_file_input`) for file/image uploads. In the mobile WebView, `<input type="file" accept="image/*">` triggers the OS file picker. This works out of the box on both iOS and Android — the system media picker appears without any additional plugin work.

However, for a more native-quality experience (direct access to photo library with preview grid, direct camera capture button), a supplemental native picker is preferred:

**iOS declarations:**
```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>Flint accesses your photo library to share images in channels.</string>
<key>NSPhotoLibraryAddUsageDescription</key>
<string>Flint saves received images to your photo library.</string>
```

**Android declarations:**
```xml
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
<uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />
```

**Strategy for MVP:** Rely on the native browser file picker (`<input type="file">` in WKWebView/WebView) — this is already fully functional and requires no additional plugin work. The native-quality PHPickerViewController/MediaStore integration is deferred to a post-launch polish pass.

---

## 5. Shared Code Strategy

### Cargo Workspace

The root `Cargo.toml` declares a workspace containing `desktop/src-tauri`, `mobile/src-tauri`, and `shared/flint-core`. Both app crates depend on `flint-core` via a path dependency.

```
Cargo Workspace
├── flint-core (shared/flint-core)
│   ├── deep_link.rs          ← shared validation, path allowlisting
│   └── commands.rs           ← shared command impls (send_notification, set_badge_count)
│
├── flint-desktop (desktop/src-tauri)
│   ├── depends on: flint-core
│   ├── tray.rs               ← desktop-only (system tray)
│   ├── hotkeys.rs            ← desktop-only (global shortcuts)
│   └── lib.rs                ← registers desktop plugins + flint-core commands
│
└── flint-mobile (mobile/src-tauri)
    ├── depends on: flint-core
    ├── notifications.rs      ← mobile-only (APNs/FCM token registration)
    ├── commands.rs           ← mobile-only (haptics, biometric, audio session)
    └── lib.rs                ← registers mobile plugins + flint-core commands
```

### What Goes in flint-core

Functions and types that are identical across desktop and mobile:
- `handle_deep_link()` — URL validation and WebView navigation
- `send_notification()` — the Tauri command implementation (the plugin routes to OS-appropriate delivery)
- `set_badge_count()` — badge/notification count (iOS app badge, Android notification badge)
- `FlintConfig` struct — runtime configuration (server URL, feature flags)
- Logging initialization

### What Stays Platform-Specific

Desktop-only (gated on `#[cfg(desktop)]` or listed only in `flint-desktop`):
- System tray (`tray.rs`)
- Global shortcuts / PTT (`hotkeys.rs`)
- Auto-update (`tauri-plugin-updater`)
- Auto-launch (`tauri-plugin-autostart`)
- Close-to-tray window behavior

Mobile-only (gated on `#[cfg(mobile)]` or listed only in `flint-mobile`):
- Push token registration (`notifications.rs`)
- Haptic feedback
- Biometric authentication
- Background audio session management
- Foreground voice service (Android)
- Share sheet

### Capability Files

Desktop and mobile each have their own capabilities JSON since the permission sets differ:

```
desktop/src-tauri/capabilities/default.json   # existing — global-shortcut, autostart, updater, etc.
mobile/src-tauri/capabilities/mobile.json     # new — notification, haptics, biometric, camera, share
```

---

## 6. Build and Distribution

### Development Workflow

```bash
# Phoenix server (same as always)
cd /path/to/chat_app && source .envrc && mix phx.server

# iOS Simulator
cd mobile && cargo tauri ios dev

# Android Emulator
cd mobile && cargo tauri android dev

# Physical iOS device
cd mobile && cargo tauri ios dev --device <DEVICE_UUID>
```

Tauri's dev mode on mobile points the WebView at the Phoenix dev server. Phoenix LiveReload works exactly as with the desktop — template/CSS/JS changes reflect in the mobile WebView immediately.

### iOS Build and Code Signing

**Requirements:**
- Xcode 15+ (for iOS 17 SDK)
- Apple Developer Program membership ($99/year)
- Provisioning profile and distribution certificate

**Build process:**
```bash
# Generate release build
cd mobile && cargo tauri ios build

# Output: target/aarch64-apple-ios/release/bundle/ios/Flint.ipa
```

**Signing configuration** (in `gen/apple/flint-mobile.xcodeproj`):
- Team: Flint's Apple Developer Team ID
- Bundle ID: `chat.getflint.app`
- Provisioning profile: App Store distribution profile
- Entitlements required:
  - `aps-environment: production` (APNs)
  - `com.apple.security.application-groups` (if using shared Keychain for biometric lock state)
  - Associated Domains: `applinks:app.flint.cx` (Universal Links for deep links)

**TestFlight distribution:**
1. `cargo tauri ios build` produces `.ipa`
2. Upload to App Store Connect via Xcode Organizer or `xcrun altool`
3. TestFlight processes build (5-10 minutes)
4. Add internal testers → build available in TestFlight app
5. Production submission: select build → submit for App Review

**CI/CD (GitHub Actions):**
```yaml
# .github/workflows/release-mobile.yml
# Triggered on: push to tag matching mobile-v*.*.*
on:
  push:
    tags: ['mobile-v*']

jobs:
  ios:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust targets
        run: rustup target add aarch64-apple-ios
      - name: Install Tauri CLI
        run: cargo install tauri-cli
      - name: Import signing certificate
        # Certificate + provisioning profile from GitHub Secrets
        run: # ... standard Apple code signing setup
      - name: Build iOS
        run: cd mobile && cargo tauri ios build
      - name: Upload to TestFlight
        run: xcrun altool --upload-app ...

  android:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with: { java-version: '17', distribution: 'temurin' }
      - name: Install Android SDK
        # API level 34 (Android 14) target
      - name: Install Rust targets
        run: rustup target add aarch64-linux-android armv7-linux-androideabi
      - name: Build Android
        run: cd mobile && cargo tauri android build
      - name: Sign AAB
        # Keystore from GitHub Secrets
      - name: Upload to Play Console
        uses: r0adkll/upload-google-play@v1
```

### Android Build and Code Signing

**Requirements:**
- Android Studio (for SDK tools and emulator)
- Java 17 (Gradle build system)
- Google Play Developer account ($25 one-time fee)

**Build process:**
```bash
# Generate release AAB (preferred for Play Store)
cd mobile && cargo tauri android build

# Output: gen/android/app/build/outputs/bundle/release/app-release.aab
```

**Signing:**
- Keystore generated with `keytool -genkey -v -keystore flint-release.jks`
- Keystore stored in GitHub Secrets (base64-encoded)
- App Signing by Google Play (recommended): upload a key upload certificate, Google manages the signing key for distribution

**Play Console distribution:**
1. `cargo tauri android build` produces `.aab`
2. Upload to Play Console → Internal Testing track
3. Promote to Closed Testing (beta) → Open Testing (RC) → Production
4. Rollout percentage: 10% → 50% → 100% over rolling release

### App Store Assets

**iOS (App Store Connect):**
- App icon: 1024x1024 PNG (Flint spark mark on warm-dark background)
- Screenshots: 6.7" iPhone (required), 12.9" iPad (required for Universal apps)
- App Preview videos: optional but recommended for voice channel feature

**Android (Play Console):**
- Feature graphic: 1024x500 PNG
- Screenshots: phone (required), 7" tablet, 10" tablet
- App icon: 512x512 PNG (adaptive icon with foreground/background layers)

### Version Strategy

Mobile versions follow the pattern `{major}.{minor}.{patch}` independent of the Phoenix app version. Git tags for mobile releases use the prefix `mobile-v` (e.g., `mobile-v1.0.0`).

The Phoenix server version and mobile app version are decoupled — the server is continuously deployed; the mobile app goes through App Review. Mobile API compatibility is maintained via the existing Phoenix route versioning (`/api/v1/...`) and the LiveView app itself is served from the server, so UI changes deploy instantly without app store review.

---

## 7. Mobile Bridge (JS Integration Layer)

The mobile bridge follows the identical architecture as `desktop-bridge.js` and lives at `/assets/js/mobile-bridge.js`.

### Platform Detection

```javascript
// assets/js/mobile-bridge.js
const isTauri = !!window.__TAURI__;
const isMobile = isTauri && /iPhone|iPad|iPod|Android/i.test(navigator.userAgent);
const isIOS = isTauri && /iPhone|iPad|iPod/i.test(navigator.userAgent);
const isAndroid = isTauri && /Android/i.test(navigator.userAgent);

if (isMobile) {
  initMobileBridge();
}
```

### Bridge Responsibilities

```javascript
async function initMobileBridge() {
  const { invoke } = window.__TAURI__.core;
  const { listen } = window.__TAURI__.event;

  console.log("[Flint Mobile] Bridge active");

  // 1. Register push token on launch
  try {
    const token = await invoke("register_push_token");
    // POST token to Phoenix (fire-and-forget — server stores it)
    fetch("/api/push-tokens", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token, platform: isIOS ? "ios" : "android" }),
    });
  } catch (e) {
    console.warn("[Flint Mobile] Push token registration failed:", e);
  }

  // 2. Voice channel lifecycle → background audio
  window.addEventListener("flint:voice-joined", () => {
    invoke("activate_audio_session").catch(() => {});
    if (isAndroid) invoke("start_voice_service").catch(() => {});
  });

  window.addEventListener("flint:voice-left", () => {
    invoke("deactivate_audio_session").catch(() => {});
    if (isAndroid) invoke("stop_voice_service").catch(() => {});
  });

  // 3. Haptic feedback integration
  window.addEventListener("phx:message-sent",    () => haptic(invoke, "light"));
  window.addEventListener("phx:mention-received", () => haptic(invoke, "medium"));
  window.addEventListener("phx:voice-joined",    () => haptic(invoke, "success"));

  // 4. Biometric lock on resume
  await listen("app-resumed", async () => {
    const locked = await invoke("should_prompt_biometric");
    if (locked) {
      const authed = await invoke("authenticate_biometric");
      if (!authed) {
        window.location.href = "/mobile/unlock";
      }
    }
  });

  // 5. Share sheet
  window.addEventListener("flint:share", (e) => {
    invoke("share", e.detail).catch(() => {
      navigator.clipboard?.writeText(e.detail.url);
    });
  });

  // 6. Native notifications (re-use same pattern as desktop bridge)
  window.Notification = class FlintMobileNotification {
    static get permission() { return "granted"; }
    static requestPermission() { return Promise.resolve("granted"); }
    constructor(title, options = {}) {
      invoke("send_notification", { title, body: options.body || "" })
        .catch((err) => console.warn("[Flint Mobile] notification error:", err));
    }
    // ... stub handlers same as desktop bridge
  };
}

function haptic(invoke, type) {
  invoke("haptic_feedback", { type }).catch(() => {});
}
```

### Loading in Phoenix

`mobile-bridge.js` is bundled alongside `desktop-bridge.js` by Phoenix's esbuild pipeline and loaded in `root.html.heex`:

```html
<script defer phx-track-static type="text/javascript" src={~p"/assets/app.js"}></script>
<!-- Both bridges self-activate only when their context is detected -->
```

Both bridges are included in the single `app.js` bundle. `desktop-bridge.js` activates when `window.__TAURI__` is present and the user agent is a desktop. `mobile-bridge.js` activates when `window.__TAURI__` is present and the user agent is mobile. Browser users see neither activate.

---

## 8. Security Considerations

**WebView URL restriction.** The mobile `tauri.conf.json` configures the CSP to allow connections only to `https://app.flint.cx`. The WebView cannot be navigated to arbitrary external domains.

**No credentials stored in Rust.** The Tauri mobile layer holds no authentication credentials. Session management is entirely handled by Phoenix cookies in the WebView's cookie jar, identical to browser behavior.

**Push token security.** Push tokens are stored in the Phoenix database tied to `user_id`. On logout, the client sends `invoke("unregister_push_token")` which calls the Phoenix API to delete the token row. This prevents push notifications from being delivered to a signed-out device.

**Biometric lock.** The biometric lock is a local convenience lock, not an authentication layer. The Phoenix session remains valid during the lock; biometric is only used to re-display the UI. The lock state preference is stored in the platform's secure storage (iOS Keychain, Android Keystore).

**Deep link validation.** The shared `handle_deep_link` function in `flint-core` validates all `flint://` URLs against an allowlist of safe path prefixes and rejects any paths containing `..` (path traversal). Mobile adds `magic-link/` to the allowlist; the validation logic is otherwise identical to the desktop implementation.

**App Transport Security (iOS).** iOS ATS enforces HTTPS for all network connections. The mobile app exclusively connects to `https://app.flint.cx` and `wss://app.flint.cx` — both served with ACM TLS certificates, satisfying ATS requirements with no exceptions needed.

---

## 9. Success Criteria

1. iOS and Android apps installable from TestFlight and Play Console internal track respectively
2. User can log in via magic link received in email, tapping the link opens the mobile app directly
3. All existing chat, voice, video, DM, and search features work inside the mobile WebView without modification to Phoenix code
4. Push notifications delivered for mentions and DMs when the app is backgrounded
5. Voice channel audio continues when the app is sent to the background (background audio mode active)
6. Haptic feedback fires on message send, mention receipt, and voice join
7. FaceID/TouchID lock prompt appears when returning to the app after 60+ seconds in background (when enabled by user)
8. Share sheet opens when user taps "Share invite link" with the native OS sheet populated
9. `cargo tauri ios build` and `cargo tauri android build` succeed in CI without manual intervention
10. Shared `flint-core` crate compiles without errors for all four targets: `x86_64-apple-darwin`, `aarch64-apple-darwin`, `aarch64-apple-ios`, `aarch64-linux-android`
