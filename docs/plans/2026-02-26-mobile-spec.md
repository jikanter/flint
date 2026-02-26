# Flint Mobile Application — Unified Specification

**Date:** 2026-02-26
**Status:** Implementation Specification
**Team:** Mobile Architect, Platform Architect, UX Designer, Mobile Engineer

---

## Executive Summary

Flint Mobile extends the existing Phoenix LiveView + Tauri 2.0 platform to iOS and Android using Tauri 2 Mobile. The app wraps the existing mobile-responsive web UI in native WebViews (WKWebView on iOS, Android WebView), adding native capabilities: push notifications, background audio for voice channels, haptic feedback, biometric app lock, and deep link auth.

**Framework Decision: Tauri 2 Mobile** — chosen over Capacitor/Flutter/React Native because the desktop app already uses Tauri 2, enabling a shared Rust workspace, identical bridge patterns, and zero UI rewrite.

---

## 1. Architecture

### 1.1 Project Structure

```
chat_app/
├── Cargo.toml                     # Workspace root (NEW)
├── shared/flint-core/             # Shared Rust crate (NEW)
│   ├── Cargo.toml
│   └── src/
│       ├── lib.rs
│       └── deep_link.rs
├── desktop/src-tauri/             # Existing desktop app (unchanged)
├── mobile/                        # Tauri 2 mobile app (NEW)
│   ├── src-tauri/
│   │   ├── Cargo.toml
│   │   ├── build.rs
│   │   ├── tauri.conf.json
│   │   ├── capabilities/mobile.json
│   │   └── src/
│   │       ├── lib.rs
│   │       ├── commands.rs
│   │       └── notifications.rs
│   └── src/index.html
├── assets/js/
│   ├── app.js                     # Modified: imports mobile bridge
│   ├── desktop-bridge.js          # Unchanged
│   └── mobile-bridge.js           # NEW: mobile native bridge
└── lib/
    ├── chat_app/notifications.ex            # NEW: push notification context
    ├── chat_app/notifications/device_token.ex  # NEW: device token schema
    └── chat_app_web/controllers/
        ├── mobile_controller.ex             # NEW: device token REST API
        └── well_known_controller.ex         # NEW: AASA + assetlinks
```

### 1.2 WebView Strategy

The Phoenix LiveView app renders identically inside mobile WebViews. No separate API layer is needed — the LiveView WebSocket transport carries all state and real-time updates.

- **iOS:** WKWebView (Safari engine) — full WebRTC, WASM, CSS support
- **Android:** Android WebView (Chromium) — full WebRTC, WASM, CSS support
- **Session:** Phoenix cookie-based sessions persist in WebView cookie jars across app restarts
- **Dev URL:** `http://localhost:4000` (local Phoenix server)
- **Prod URL:** `https://{PHX_HOST}` (production)

### 1.3 Shared Code Strategy

A Cargo workspace unifies desktop and mobile:

- **flint-core:** Deep link validation, shared command implementations
- **flint-desktop:** System tray, global shortcuts, auto-update (desktop-only)
- **flint-mobile:** Haptics, biometric auth, push tokens, background audio (mobile-only)

---

## 2. Platform Integration

### 2.1 Authentication Flow

1. User enters email in the app's WebView
2. Phoenix sends magic link email with `flint://magic-link/TOKEN` deep link
3. User taps link → Universal Links (iOS) / App Links (Android) open the Tauri app
4. Deep link handler navigates WebView to `/users/log-in/TOKEN`
5. Session cookie set in WebView → user authenticated

**Universal Links (iOS):** Requires AASA file at `/.well-known/apple-app-site-association`
**App Links (Android):** Requires DAL file at `/.well-known/assetlinks.json`

### 2.2 Push Notifications

**Architecture:**
```
Message PubSub → NotificationDispatcher → Pigeon (APNs/FCM) → Device
```

**Server-side:**
- New `device_tokens` table: `user_id`, `token`, `platform`, `device_id`
- New `ChatApp.Notifications` context with `register_device/4`, `send_push/2`
- REST endpoint `POST /api/mobile/device_tokens` for token registration
- Pigeon library for APNs HTTP/2 and FCM HTTP v1

**Client-side:**
- Mobile bridge requests push permission on launch
- Retrieves device token via Tauri notification plugin
- POSTs token to server endpoint

### 2.3 Background Behavior

- **Voice channels:** iOS `UIBackgroundModes: audio` + AVAudioSession `.voiceChat` mode
- **Android:** Foreground service with persistent notification while in voice
- **Message notifications:** Server-side push via APNs/FCM when app is backgrounded
- **Reconnection:** Faster mobile backoff (500ms, 1s, 2s, 5s, cap 10s)

### 2.4 Server-Side Changes

| Change | Priority |
|--------|----------|
| `check_origin` for `https://tauri.localhost` | Required |
| `device_tokens` migration | Required |
| `ChatApp.Notifications` context | Required |
| Push sending via Pigeon | Required |
| Device token REST endpoint | Required |
| AASA + assetlinks.json serving | Required |
| Pigeon dependency in mix.exs | Required |

---

## 3. Mobile UX Design

### 3.1 Navigation

- **Bottom tab bar:** Home (servers), DMs, Search, Notifications, Profile
- **Three-panel swipe:** Server rail → Channel list → Chat (existing SwipeNav hook)
- **Voice bar:** Persistent 52px bar above tab bar during active voice sessions
- **Back gestures:** iOS swipe-from-edge, Android hardware back

### 3.2 Interactions

| Gesture | Action |
|---------|--------|
| Long press message (500ms) | Context menu (react, reply, edit, delete, pin, copy) |
| Swipe right on message | Quick reply |
| Double-tap message | Quick react (most-used emoji) |
| Pull down past 64px | Pull-to-refresh |
| Pinch on image | Lightbox zoom |

### 3.3 Haptic Feedback

| Action | Type |
|--------|------|
| Send message | Light impact |
| Join voice | Success notification |
| Mute toggle | Selection feedback |
| Long-press context menu | Medium impact |
| Error | Error notification |

### 3.4 Adaptive Layout

| Breakpoint | Layout |
|-----------|--------|
| ≤375px (iPhone SE) | Single panel, compact icons, no tab labels |
| 376-430px (iPhone) | Standard single panel |
| 768px+ (iPad) | Three-column simultaneous display |

---

## 4. Implementation Phases

### Phase 1: Scaffold (Week 1)
- Cargo workspace, shared crate, mobile Tauri project
- iOS/Android configuration (bundle ID, permissions, entitlements)
- WebView loading Phoenix LiveView
- Basic navigation verification

### Phase 2: Mobile Bridge (Week 2)
- `mobile-bridge.js` with platform detection
- Safe area inset reporting via CSS custom properties
- Keyboard height tracking
- Haptic feedback integration
- Share sheet, permission bridge

### Phase 3: Push Notifications (Week 3)
- APNs + FCM setup
- Pigeon integration on Phoenix side
- Device token registration endpoint
- Push dispatch from PubSub handlers
- Deep link from notification tap

### Phase 4: Voice & Media (Week 4)
- WebRTC verification in mobile WebViews
- Background audio entitlements (iOS/Android)
- Audio session management
- Camera permission flow

### Phase 5: Polish (Week 5)
- App icons and splash screens
- Universal Links / App Links
- Biometric app lock
- Status bar styling

### Phase 6: CI/CD (Week 6)
- GitHub Actions `release-mobile.yml`
- iOS → TestFlight, Android → Play Console
- Code signing automation

---

## 5. Risk Register

| Risk | Likelihood | Mitigation |
|------|-----------|-----------|
| Android WebView WebRTC issues | Medium | Override `onPermissionRequest`, min WebView v105 |
| iOS background audio rejection | Medium | Only activate AVAudioSession during voice, document in store listing |
| App Store WebView policy (4.2) | Low-Medium | Demonstrate native features: push, biometric, haptics, background audio |
| Cookie loss on app update | Medium | Implement session restore from Keychain/Keystore fallback |
| Rust CI compile times | High | Cache Cargo registry, use sccache, split PR checks from release builds |

---

## 6. Success Criteria

1. iOS/Android installable from TestFlight and Play Console
2. Magic link auth opens in-app via Universal/App Links
3. All chat, voice, video, DM features work in mobile WebView
4. Push notifications for mentions/DMs when backgrounded
5. Voice audio continues when app is backgrounded
6. Haptic feedback on key interactions
7. CI builds succeed on `mobile-v*` tags
