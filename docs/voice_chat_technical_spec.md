# Voice Chat Technical Specification for Gaming
## Research Findings & Implementation Requirements

**Target:** Discord-clone for the gaming community
**Date:** 2026-02-19
**Status:** Research / Pre-implementation

---

## Table of Contents

1. [Latency Requirements](#1-latency-requirements)
2. [Audio Quality](#2-audio-quality)
3. [Gaming-Specific Features](#3-gaming-specific-features)
4. [Reliability Under Gaming Conditions](#4-reliability-under-gaming-conditions)
5. [Performance Impact](#5-performance-impact)
6. [Community Expectations](#6-community-expectations)
7. [Architecture Recommendations](#7-architecture-recommendations)

---

## 1. Latency Requirements

### 1.1 Industry Standards (ITU-T G.114)

The ITU-T G.114 recommendation defines the following mouth-to-ear (end-to-end) latency thresholds:

| Latency Range     | User Experience                                    |
|-------------------|----------------------------------------------------|
| 0 - 150 ms        | Transparent interactivity; suitable for all uses   |
| 150 - 275 ms      | Acceptable; most users satisfied                   |
| 275 - 385 ms      | Degraded; some users dissatisfied                  |
| > 400 ms          | Unacceptable for general network planning          |

**For gaming voice chat, we must target < 100 ms mouth-to-ear latency.** Competitive gamers notice delays above 80-100 ms. Casual gamers tolerate up to ~150 ms but prefer lower.

### 1.2 Glass-to-Glass vs. Mouth-to-Ear Latency

**Mouth-to-ear latency** is the total time from when a speaker vocalizes to when the listener hears it. This is the metric that matters for voice chat. It comprises:

| Component                     | Target (ms) | Notes                                    |
|-------------------------------|-------------|------------------------------------------|
| Microphone capture + OS buffer | 5 - 10      | Depends on audio driver & buffer size    |
| Encoding (Opus)               | 2.5 - 26.5  | Depends on frame size (see below)        |
| Network transmission (one-way) | 20 - 60     | Varies by region; SFU adds ~1-2 ms hop   |
| Jitter buffer (receiver)      | 20 - 60     | Adaptive; tuned for gaming               |
| Decoding (Opus)               | ~2          | Negligible                               |
| Playback buffer + DAC          | 5 - 10      | Depends on audio driver & buffer size    |
| **Total target**              | **< 100**   | **Competitive: < 70 ms ideal**           |

**Glass-to-glass latency** additionally includes display rendering and is relevant for video, not voice.

### 1.3 How Latency Affects Gameplay Coordination

- **< 50 ms:** Indistinguishable from in-person. Enables real-time callouts in FPS/MOBA games. This is what Mumble achieves in ideal conditions.
- **50 - 100 ms:** Good for competitive play. Players can coordinate pushes, rotations, and callouts effectively.
- **100 - 200 ms:** Noticeable delay. Callouts arrive slightly after they are relevant. Overlapping conversation becomes awkward.
- **> 200 ms:** Severely impacts coordination. Players begin talking over each other. Double-talk becomes confused.

### 1.4 Competitor Latency Comparison

| Platform     | Typical Mouth-to-Ear Latency | Frame Size | Architecture     | Notes                                      |
|-------------|------------------------------|------------|------------------|--------------------------------------------|
| **Mumble**  | 30 - 50 ms                   | 10 ms      | Client-server    | Sub-20 ms in ideal conditions; gold standard for latency |
| **TeamSpeak** | 40 - 80 ms                 | 20 ms      | Client-server    | Low overhead; favored by competitive teams |
| **Discord** | 60 - 120 ms                  | 20 ms      | SFU (C++)        | Higher due to cloud routing; trades latency for features |
| **Our Target** | **40 - 80 ms**            | **10-20 ms** | **SFU**        | **Match TeamSpeak; beat Discord**          |

### 1.5 Recommendations

- Default frame size: **20 ms** (best quality/latency tradeoff).
- Offer a "low latency mode" with **10 ms** frames for competitive users (note: some audio drivers struggle with 10 ms).
- Deploy voice servers in **13+ regions** (Discord uses 13 regions, 30+ data centers).
- Measure and display real-time voice latency in the UI (like Discord's "Voice Connected" ping display).

---

## 2. Audio Quality

### 2.1 Opus Codec Configuration

Opus is the required codec. It is the industry standard used by Discord, Mumble (since v1.2.4), and modern TeamSpeak. Key properties:

| Parameter              | Value                        | Notes                                       |
|------------------------|------------------------------|---------------------------------------------|
| Codec                  | Opus (RFC 6716)              | Required; no alternative                    |
| Sample rate            | 48 kHz                       | Opus native rate; Discord uses 48 kHz       |
| Frame sizes            | 2.5, 5, 10, 20, 40, 60 ms   | Default 20 ms; 10 ms for low-latency mode  |
| Channels               | Mono (voice), Stereo (music) | Default mono for voice chat                 |
| Application mode       | `OPUS_APPLICATION_VOIP`      | Optimizes for speech; enables in-band FEC   |
| Algorithmic delay      | 26.5 ms (20 ms frames)      | 22.5 ms with defaults                      |
| Complexity             | 5 - 10                       | Higher = better quality, more CPU. Default 10 on desktop, 5 on mobile |

### 2.2 Bitrate Ranges

| Mode             | Bitrate Range       | Default    | Notes                                           |
|------------------|---------------------|------------|-------------------------------------------------|
| Voice (free tier) | 8 - 96 kbps        | 64 kbps    | Discord free tier caps at 96 kbps               |
| Voice (boosted)  | Up to 128 kbps      | 96 kbps    | Discord Level 1 boost                           |
| High quality     | Up to 256 kbps      | 128 kbps   | Discord Level 1+                                |
| Music mode       | Up to 384 kbps      | 256 kbps   | Discord Level 2+ (stereo, full frequency range) |
| Minimum viable   | 32 kbps             | -          | Fallback for severely constrained networks      |

**Recommendations:**
- Default channel bitrate: **64 kbps** (mono voice) -- proven adequate by Discord.
- Allow server owners to configure up to **96 kbps** free, **384 kbps** with premium.
- Support adaptive bitrate that degrades gracefully under congestion.
- Bandwidth per user in a voice channel: approximately **6-12 KB/s** at 64 kbps (with overhead).

### 2.3 Voice Mode vs. Music Mode

Discord differentiates two processing pipelines:

**Voice Mode (default):**
- `OPUS_APPLICATION_VOIP` application mode
- Mono encoding
- Aggressive noise suppression enabled
- Automatic Gain Control (AGC) enabled
- Echo cancellation enabled
- Vocal frequency enhancement
- Consonant clarity improvement
- In-band FEC enabled
- Typical bitrate: 32-96 kbps

**Music Mode:**
- `OPUS_APPLICATION_AUDIO` application mode
- Stereo encoding
- Noise suppression disabled (or minimal)
- AGC disabled
- Full frequency range preservation (20 Hz - 20 kHz)
- Stereo imaging maintenance
- Dynamic range preservation
- In-band FEC typically disabled (higher bitrate compensates)
- Typical bitrate: 128-384 kbps

**Recommendation:** Implement both modes. Music mode should be a per-user toggle (not per-channel) so that a streamer/DJ can enable it while other users stay in voice mode.

### 2.4 Noise Suppression

Three tiers of noise suppression should be supported:

**Tier 1: RNNoise (lightweight, open-source)**
- Based on recurrent neural networks (GRU architecture)
- Model size: only **85 KB**
- CPU: runs **60x faster than real-time** on x86; **7x faster than real-time** on Raspberry Pi 3
- Algorithmic latency: ~10 ms
- 22 Bark-scale frequency bands
- Excellent for: keyboard clicks, fan noise, background hum
- Limitation: can struggle with sudden loud noises (door slams)
- **This should be the default noise suppression tier**

**Tier 2: Krisp-style deep learning (premium)**
- Deep learning models trained on vast datasets of speech + noise
- Higher CPU usage than RNNoise
- Better at complex noise environments (pets, construction, multiple speakers)
- Can introduce audio artifacts at highest suppression levels
- **Offer as premium/optional tier**

**Tier 3: None (raw audio)**
- For music mode, studio microphone users, or users who prefer no processing
- Useful when external hardware/software handles noise suppression

**Recommendation:** Default to RNNoise (Tier 1). Allow users to switch between tiers in settings. Disable all suppression automatically when music mode is enabled.

### 2.5 Echo Cancellation

- Use WebRTC's **AEC3** algorithm (Acoustic Echo Cancellation, 3rd generation)
- AEC3 is the standard used by Discord and most WebRTC-based applications
- Handles double-talk scenarios (both parties speaking simultaneously)
- Must be enabled by default but toggleable (users with headphones rarely need it)
- Speaker-mic users and laptop users absolutely require it

### 2.6 Automatic Gain Control (AGC)

- Normalize volume levels across users with different microphone setups
- Use WebRTC's built-in AGC module
- Should be enabled by default
- Allow user override ("Don't auto-adjust my input volume")
- Target output level: approximately **-18 dBFS to -12 dBFS** for comfortable listening

---

## 3. Gaming-Specific Features

### 3.1 Push-to-Talk (PTT)

**Implementation requirements:**
- Global hotkey capture (must work even when game is focused/fullscreen)
- Key-down latency: **< 20 ms** from keypress to mic activation
- Configurable key binding (support mouse buttons, keyboard keys, gamepad buttons)
- Visual indicator when PTT is active (both in overlay and main UI)
- Configurable **release delay**: 100-500 ms (default 200 ms) to prevent clipping the end of phrases
- **No audio should be transmitted until PTT key is pressed** (privacy-critical)

**Platform considerations:**
- Windows: Use low-level keyboard hooks (`SetWindowsHookEx` with `WH_KEYBOARD_LL`) or raw input API
- macOS: Accessibility permissions required for global hotkey capture
- Linux: X11/XCB input grabbing; Wayland makes global hotkeys more complex

### 3.2 Voice Activity Detection (VAD)

**Tuning for gaming environments:**
- Default threshold should filter out: keyboard/mouse clicks, light fan noise, distant TV
- Should NOT filter out: normal speaking voice, excited callouts, whispering
- Discord reports an inherent **~200 ms** delay with VAD due to analysis time
- **Our target: < 100 ms VAD activation latency**

**Implementation:**
- Use WebRTC's built-in VAD as baseline
- Combine with RNNoise for better discrimination between speech and noise
- Provide a manual sensitivity slider (like Discord's "Input Sensitivity" slider)
- Auto mode: automatically detect speech threshold
- Manual mode: user sets the threshold with visual feedback (real-time audio level meter)
- **Hangover time:** 300-500 ms after speech stops before closing the gate (prevents clipping)

### 3.3 Overlay Integration

**Requirements:**
- Show "who is speaking" indicator while in-game
- Display user avatar/name with brightness change when speaking
- Must work in fullscreen exclusive, borderless windowed, and windowed modes
- Position must be configurable (corners, edges)
- Must be **optional** (many gamers disable overlays for performance)

**Technical approach:**
- Windows: DirectX/Vulkan hook injection (similar to Discord overlay)
- Alternative: Companion transparent window (lighter weight, no injection)
- Expose **RPC API** on localhost (Discord uses ports 6463-6472) so third-party overlays can integrate
- **CPU impact target: < 1% additional CPU when overlay is active**

**Known issues to avoid:**
- Discord's overlay has been reported to cause 20-40 FPS drops
- Discord's overlay breaks G-Sync/FreeSync in borderless windowed mode
- Our overlay must be engineered to avoid these problems (prefer transparent window approach over hook injection)

### 3.4 Priority Speaker

- Server role permission that lowers other users' volumes when the priority speaker talks
- Attenuation amount: configurable, default **80% reduction** of other users
- Can be assigned per-role or per-user at the channel level
- Visual indicator in overlay and UI when priority speaker is active
- Useful for raid leaders, team captains, coaches

### 3.5 Per-User Volume Control

- Right-click any user to adjust their volume from **0% to 200%** (Discord caps at 200%)
- Volume setting persists per-user across sessions
- Separate from the system/master volume
- Implement as a client-side gain multiplier applied after decoding
- Store preferences locally (not server-side -- this is a personal preference)

### 3.6 Attenuation (Game Audio Ducking)

- When someone speaks in voice chat, automatically lower game/system audio
- Configurable: 0% (off) to 100% reduction
- Default: **50% attenuation**
- Applies to: all system audio except the voice chat application itself
- Implementation: Use OS audio session APIs (Windows Audio Session API / WASAPI on Windows, CoreAudio on macOS)
- Should be **instant** (< 20 ms) with a smooth fade to avoid jarring cuts

### 3.7 Spatial Audio / 3D Audio

**Current state:** Discord does NOT natively support spatial audio. This is a frequently requested feature with many community posts asking for it.

**What competitors offer:**
- **Mumble** has native positional audio: it modifies audio to position other players' voices according to their relative in-game position (direction and distance). Position data is sent with every audio packet.
- **TeamSpeak** supports spatial audio via plugins (used heavily by Arma 3, FiveM, RedM communities)

**Recommendation:** Implement spatial audio as a **differentiating feature**:
- Support the "cocktail party" mode: each user's voice comes from a fixed position in the stereo field based on their position in the voice channel list (left, center, right, etc.)
- Support game-linked positional audio via a plugin API that games can integrate with
- Expose a simple API: `setUserPosition(userId, x, y, z)` that any game mod or plugin can call
- Use HRTF (Head-Related Transfer Function) processing for headphone spatialization
- This would be a significant competitive advantage over Discord

### 3.8 Soundboard

- Play short audio clips (< 5 seconds, < 512 KB MP3) into voice channels
- All users hear the clip simultaneously
- Per-server sound library with **8 default slots** (expandable with premium)
- Each sound has: name, emoji indicator, default volume level
- User-adjustable soundboard volume (separate slider from voice volume)
- Permission-gated: server admins control who can upload/play sounds
- Cross-server soundboard access as a premium feature
- **Rate limiting required** to prevent spam (e.g., max 1 sound per 5 seconds per user)

---

## 4. Reliability Under Gaming Conditions

### 4.1 Packet Loss Handling

Gaming networks are inherently lossy, especially WiFi. Voice must tolerate:

| Packet Loss Rate | Expected Quality     | Strategy                            |
|------------------|----------------------|-------------------------------------|
| 0 - 1%           | Transparent          | No intervention needed              |
| 1 - 5%           | Minor artifacts      | In-band FEC recovers most losses    |
| 5 - 15%          | Noticeable but usable | FEC + PLC (Packet Loss Concealment) |
| 15 - 30%         | Degraded             | Aggressive FEC + bitrate reduction  |
| > 30%            | Severely degraded    | Show "poor connection" indicator    |

### 4.2 Forward Error Correction (FEC) Strategy

**Opus In-Band FEC:**
- Each Opus voice frame includes a lower-bitrate re-encoding of the **previous** frame
- When a packet is lost, the decoder decodes the FEC data from the **next** arriving packet
- Overhead: approximately **20-30%** additional bitrate
- Limitation: can only recover the **immediately preceding** frame (not multiple consecutive losses)
- Enable FEC by default in VOIP mode: `opus_encoder_ctl(enc, OPUS_SET_INBAND_FEC(1))`
- Set expected packet loss: `opus_encoder_ctl(enc, OPUS_SET_PACKET_LOSS_PERC(expectedLoss))`

**Decoder-side operation when a packet is lost:**
1. Receive packet N+1
2. Decode packet N+1 with FEC enabled to recover lost packet N
3. Decode packet N+1 normally to get current audio

**Additional FEC (for high-loss environments):**
- Consider RFC 8854 (WebRTC FEC) using FlexFEC or UlpFEC for packet-level redundancy
- Send duplicate packets with a time offset as a fallback

### 4.3 Jitter Buffer Tuning for Gaming

**WebRTC NetEQ** is the baseline adaptive jitter buffer:

| Parameter                   | Gaming Value     | Standard VoIP Value | Notes                                     |
|-----------------------------|------------------|---------------------|--------------------------------------------|
| Initial buffer size         | 20 ms            | 40 ms               | Lower for gaming; accept more risk         |
| Maximum buffer size         | 150 ms           | 400 ms              | Cap to prevent excessive delay             |
| Preferred delay             | 30 - 40 ms       | 40 - 60 ms          | Tuned for interactive gaming               |
| Adaptation rate             | Aggressive        | Moderate             | Quickly shrink buffer when jitter improves |
| Packet reordering tolerance | 2 packets         | 3 packets            | Minimal; accept loss over delay            |

**Key principle for gaming:** It is better to drop a late packet than to increase buffer delay. Gamers prefer the occasional audio glitch over consistent high latency.

**Recommendation:** Expose a "latency vs. quality" preference slider:
- "Performance" mode: minimal jitter buffer, accepts more glitches
- "Balanced" mode: moderate jitter buffer (default)
- "Quality" mode: larger jitter buffer, smoother audio, higher latency

### 4.4 Handling Network Switches

When a gamer switches from WiFi to ethernet, toggles a VPN, or their IP changes:

**Session resumption protocol (modeled on Discord v8):**
1. Maintain a **sequence number** on all voice gateway messages
2. On disconnect, attempt **resume** with last received sequence number
3. Server buffers recent messages and re-sends missed ones on successful resume
4. If buffer has been flushed (too much time elapsed), fall back to full reconnect
5. UDP connection re-establishment should be transparent to the user

**Reconnection strategy:**
- Detect network change within **< 500 ms** (monitor OS network interfaces)
- Attempt ICE restart (WebRTC) or UDP hole-punch re-establishment
- If UDP fails, fall back to WebRTC (TCP-based TURN relay as last resort)
- Maximum reconnection attempts: 5, with exponential backoff (1s, 2s, 4s, 8s, 16s)
- Show "Reconnecting..." indicator after 2 seconds of disconnection
- **Target: seamless reconnection in < 3 seconds** for network switches

### 4.5 Bandwidth Competition with Games

When a game is consuming heavy bandwidth (downloads, streaming, large map loads):

- Implement adaptive bitrate: detect congestion via packet loss/RTT increase, reduce voice bitrate
- Minimum viable voice bitrate: **16 kbps** (intelligible speech)
- Comfortable minimum: **32 kbps**
- Use DSCP/QoS marking on voice packets: **EF (Expedited Forwarding, DSCP 46)** -- but note that many routers mishandle QoS, so do not depend on it
- Voice packets should be small (< 200 bytes at low bitrate) to minimize queuing delay
- Consider implementing a congestion control algorithm that prioritizes voice stability

---

## 5. Performance Impact

### 5.1 CPU Usage Targets

**Critical principle:** Gamers will not tolerate frame drops. Voice chat must be invisible in CPU profiling.

| Component                    | CPU Target (single core %) | Notes                                       |
|------------------------------|---------------------------|---------------------------------------------|
| Opus encoding (per channel)  | < 2%                      | Opus is designed to be lightweight           |
| Opus decoding (per user)     | < 1%                      | Decoding is cheaper than encoding            |
| Noise suppression (RNNoise)  | < 1%                      | 85 KB model; runs 60x faster than real-time  |
| Noise suppression (Krisp-style) | 3 - 8%                 | Deep learning; significantly heavier         |
| Echo cancellation (AEC3)     | < 1%                      | WebRTC optimized                             |
| Jitter buffer + mixer        | < 0.5%                    | Negligible                                   |
| Overlay rendering            | < 1%                      | Must not interfere with game rendering       |
| **Total voice pipeline**     | **< 5%**                  | **On a modern quad-core CPU**                |

**Absolute ceiling: voice chat must not cause > 2 FPS drop in any game.**

### 5.2 Memory Footprint

| Component              | Memory Target | Notes                                       |
|------------------------|---------------|---------------------------------------------|
| Voice pipeline total   | < 50 MB       | Encoding, decoding, buffers, processing     |
| RNNoise model          | ~85 KB        | Extremely lightweight                        |
| Krisp-style model      | 20 - 50 MB    | Major memory cost if using deep learning NS  |
| Per-user audio buffer  | ~200 KB       | Jitter buffer + decode buffer per participant|
| Overlay                | < 30 MB       | Texture + render state                       |
| **Total application**  | **< 150 MB**  | **Voice-only footprint (excluding text chat)**|

**Context:** Discord has been reported using 1-3 GB of RAM total (including Electron/Chromium). Users consider this excessive. Our voice-only component should stay well under 150 MB.

### 5.3 Achieving Low CPU Usage

Discord's approach (and our recommendations):

1. **Use native code for the hot path**: Discord's SFU is written in C++. Encoding/decoding should be native (Rust or C), not running in a JavaScript VM.
2. **Avoid mixing on the client**: The SFU forwards individual streams; each client decodes and mixes. This distributes CPU but keeps server costs low.
3. **Use hardware acceleration where available**: Some platforms offer hardware-accelerated audio processing.
4. **Opus complexity tuning**: Use complexity 10 on desktop (best quality), reduce to 5 on mobile or low-end hardware.
5. **Process audio on a dedicated thread**: Never let voice processing compete with the game for the main/render thread.
6. **Batch processing**: Process audio in frame-sized chunks rather than sample-by-sample.
7. **Disable unnecessary processing**: If user has headphones, skip echo cancellation. If mic has built-in noise cancellation, allow disabling software NS.

---

## 6. Community Expectations

### 6.1 Table Stakes (Must Have at Launch)

These features are non-negotiable. Without them, gamers will not consider switching:

- [ ] Low-latency voice chat (< 100 ms mouth-to-ear)
- [ ] Push-to-talk with configurable global hotkey
- [ ] Voice activity detection with sensitivity control
- [ ] Per-user volume control (0-200%)
- [ ] Server/channel-based voice rooms (join/leave freely)
- [ ] Noise suppression (at minimum RNNoise-tier)
- [ ] Echo cancellation (default on)
- [ ] Automatic gain control
- [ ] Mute/deafen self controls
- [ ] Server mute/deafen (admin controls)
- [ ] Visual "who is talking" indicators
- [ ] Voice connection quality indicator (ping/latency display)
- [ ] Works while game is in fullscreen (no alt-tab required for basic functions)
- [ ] Low CPU usage (< 5% total)
- [ ] Free tier with acceptable quality (64 kbps)

### 6.2 Expected (Should Have Soon After Launch)

- [ ] Overlay showing who is speaking in-game
- [ ] Attenuation / audio ducking
- [ ] Soundboard
- [ ] Priority speaker roles
- [ ] Screen sharing with audio
- [ ] Mobile voice chat (iOS/Android)
- [ ] Music mode / high-quality audio mode
- [ ] Voice channel user limits
- [ ] Channel-level bitrate configuration
- [ ] AFK timeout (auto-move to AFK channel)

### 6.3 Differentiators (Nice to Have / Competitive Advantages)

- [ ] Spatial / 3D / positional audio (Discord lacks this; Mumble has it)
- [ ] Sub-50ms latency "competitive mode"
- [ ] Self-hosted server option (appeals to privacy-conscious TeamSpeak/Mumble users)
- [ ] End-to-end encryption for voice (growing demand)
- [ ] AI-powered real-time voice translation
- [ ] Voice effects / voice changer
- [ ] Recording / clipping of voice chat moments
- [ ] Integration API for game developers (spatial audio, rich presence)
- [ ] Lower resource usage than Discord (not hard given Discord uses Electron)

### 6.4 What Makes Gamers Switch

**Reasons gamers leave Discord for alternatives:**
1. **Performance concerns**: Discord's Electron-based client uses too much CPU/RAM
2. **Latency**: Competitive players need sub-50ms latency that Discord cannot provide
3. **Privacy/control**: Desire for self-hosted servers (TeamSpeak/Mumble appeal)
4. **UI bloat**: Discord's March 2025 UI overhaul was widely criticized; gamers want simplicity
5. **Monetization friction**: Audio quality locked behind Nitro/boosts feels anti-user
6. **Age verification backlash**: Discord's 2025 age verification caused a significant user exodus
7. **Overlay issues**: Discord's overlay causes performance problems in games

**Reasons gamers stay with Discord despite complaints:**
1. **Network effects**: "Everyone is already on Discord"
2. **Feature breadth**: Text chat, voice, video, screen share, bots, all in one place
3. **Free and easy**: No server setup, no port forwarding, instant invite links
4. **Community/server discovery**: Finding and joining gaming communities is frictionless

### 6.5 Common Complaints About Voice Chat

| Complaint                               | Frequency | Our Mitigation                              |
|-----------------------------------------|-----------|---------------------------------------------|
| Voice delay / latency                   | Very High | Optimized codec settings, regional servers   |
| Background noise / keyboard sounds      | High      | RNNoise default, Krisp-tier option           |
| Robot/garbled voice                      | High      | Adaptive bitrate, FEC, jitter buffer tuning  |
| CPU usage / FPS drops                   | High      | Native code, no Electron, lightweight overlay|
| Overlay breaks G-Sync / causes FPS drop | Medium    | Non-injecting overlay approach               |
| Can't hear quiet users / loud users     | Medium    | AGC + per-user volume + compressor           |
| Disconnects / reconnection failures     | Medium    | Session resumption, fast reconnect           |
| No spatial audio                        | Medium    | Implement it (differentiator)                |
| Echo from speaker users                 | Medium    | AEC3 default-on                              |
| Noise suppression too aggressive        | Low       | Multiple NS tiers, easy toggle               |

---

## 7. Architecture Recommendations

### 7.1 Server Architecture

Based on Discord's proven architecture:

```
Client (Native App)
  |
  |-- WebSocket (signaling, control plane)
  |-- UDP (voice data, encrypted with XSalsa20-Poly1305 or AES-256-GCM)
  |
  v
Voice Gateway (Elixir/Erlang)
  |-- Session management
  |-- Room state
  |-- Codec negotiation
  |-- Sequence tracking for resumption
  |
  v
SFU (Selective Forwarding Unit) -- Rust or C++
  |-- Receives encrypted voice packets from each client
  |-- Forwards to all other clients in the channel
  |-- No mixing (client-side mixing)
  |-- No decryption of audio (end-to-end possible)
  |-- Speaking indication forwarding
  |-- Bandwidth estimation per client
```

**Why SFU over MCU (Mixing) or P2P:**
- **P2P**: Breaks at > 4 users (bandwidth grows O(n^2)); no admin controls (mute/deafen)
- **MCU**: Server must decode + mix + re-encode; extremely expensive at scale; adds latency
- **SFU**: Forwards packets without processing; scales well; allows per-user volume on client; supports E2E encryption

### 7.2 Client Audio Pipeline

```
Microphone Input
  --> OS Audio Capture (WASAPI / CoreAudio / ALSA+PulseAudio)
  --> Resample to 48 kHz if needed
  --> Echo Cancellation (AEC3)
  --> Noise Suppression (RNNoise or Krisp-tier)
  --> Automatic Gain Control
  --> Voice Activity Detection / PTT Gate
  --> Opus Encoding (VOIP mode, 20ms frames, 64kbps default)
  --> Add FEC data
  --> Encrypt (XSalsa20-Poly1305)
  --> UDP Send to SFU

Incoming Audio (per remote user):
  --> UDP Receive from SFU
  --> Decrypt
  --> Jitter Buffer (adaptive, gaming-tuned)
  --> Opus Decode
  --> Per-user volume adjustment
  --> Optional: Spatial audio positioning (HRTF)
  --> Mix all decoded streams
  --> Apply attenuation (duck if someone is speaking)
  --> OS Audio Output (WASAPI / CoreAudio / ALSA+PulseAudio)
```

### 7.3 Recommended Technology Stack

| Component           | Recommended Technology        | Rationale                                    |
|--------------------|-------------------------------|----------------------------------------------|
| Voice server (SFU)  | Rust (or C++)                | Performance-critical; memory safety with Rust |
| Signaling server     | Elixir/Phoenix               | Already in use; excellent for real-time       |
| Client voice engine  | Rust (compiled to native)    | Cross-platform, low overhead                  |
| Opus bindings        | libopus (C) via FFI          | Reference implementation; best performance    |
| Noise suppression    | RNNoise (C) via FFI          | 85 KB model, 60x real-time                    |
| Echo cancellation    | WebRTC AEC3 (C++) via FFI    | Industry standard                             |
| Transport            | UDP primary, WebRTC fallback | UDP for lowest latency; WebRTC for NAT traversal |
| Encryption           | XSalsa20-Poly1305            | Discord's choice; fast, secure                |

### 7.4 Bandwidth Budget (Per User)

| Scenario                       | Upload (kbps) | Download (kbps per remote user) | Notes                |
|--------------------------------|---------------|----------------------------------|----------------------|
| Voice chat (64 kbps, mono)     | ~80           | ~80                              | With overhead + FEC  |
| Voice chat (96 kbps, mono)     | ~115          | ~115                             | Higher quality       |
| Music mode (256 kbps, stereo)  | ~290          | ~290                             | Full quality         |
| 5-person voice channel @ 64kbps | ~80 up       | ~320 down                        | 4 remote users       |
| 25-person voice channel @ 64kbps| ~80 up       | ~1920 down                       | 24 remote users      |

For large channels (> 25 users), consider server-side mixing or selective forwarding based on who is speaking (only forward active speakers).

---

## Sources

- [ITU-T G.114 One-way transmission time](https://www.itu.int/rec/dologin_pub.asp?lang=e&id=T-REC-G.114-200305-I!!PDF-E&type=items)
- [Discord: How Discord Handles 2.5M Concurrent Voice Users Using WebRTC](https://discord.com/blog/how-discord-handles-two-and-half-million-concurrent-voice-users-using-webrtc)
- [Discord Audio Bitrate FAQ](https://support.discord.com/hc/en-us/articles/11635925354775-Audio-Bitrate-FAQ)
- [Discord Voice Input Modes 101](https://support.discord.com/hc/en-us/articles/211376518-Voice-Input-Modes-101-Push-to-Talk-Voice-Activated)
- [Discord Krisp FAQ](https://support.discord.com/hc/en-us/articles/360040843952-Krisp-FAQ)
- [Discord Priority Speaker](https://support.discord.com/hc/en-us/articles/360011876531-Setting-up-Priority-Speaker)
- [Discord Game Overlay 101](https://support.discord.com/hc/en-us/articles/217659737-Game-Overlay-101)
- [Discord Soundboard Guide](https://support.discord.com/hc/en-us/articles/12612888127767-Discord-Soundboard-Guide-Using-Adding-and-Managing-Sounds)
- [Discord Voice Connections Documentation](https://discord.com/developers/docs/topics/voice-connections)
- [Discord's Voice Stack: How Rust, Elixir, and WebRTC Power 150 Million Voices](https://medium.com/@theopinionatedev/discords-voice-stack-how-rust-elixir-and-webrtc-power-150-million-voices-9c03465aa194)
- [Opus Codec Official Site](https://opus-codec.org/)
- [Opus RFC 6716](https://tools.ietf.org/html/rfc6716)
- [Opus Recommended Settings](https://wiki.xiph.org/Opus_Recommended_Settings)
- [Opus In-Band FEC Guide](https://ddanilov.me/how-to-enable-in-band-fec-for-opus-codec/)
- [RFC 7587: RTP Payload Format for Opus](https://www.rfc-editor.org/rfc/rfc7587.html)
- [RFC 8854: WebRTC Forward Error Correction Requirements](https://www.rfc-editor.org/rfc/rfc8854.html)
- [RNNoise: Learning Noise Suppression](https://jmvalin.ca/demo/rnnoise/)
- [RNNoise GitHub Repository](https://github.com/xiph/rnnoise)
- [Mumble Audio Settings Documentation](https://www.mumble.info/documentation/user/audio-settings/)
- [Mumble Positional Audio Documentation](https://www.mumble.info/documentation/user/positional-audio/)
- [Mumble FEC Discussion (GitHub)](https://github.com/mumble-voip/mumble/issues/4519)
- [Mumble Latency Reduction (GitHub)](https://github.com/mumble-voip/mumble/issues/3502)
- [WebRTC NetEQ Jitter Buffer](https://webrtchacks.com/how-webrtcs-neteq-jitter-buffer-provides-smooth-audio/)
- [WebRTC AEC Echo Cancellation](https://telecom.altanai.com/2022/03/09/aec-echo-cancellation-in-webrtc/)
- [VoIP for Gaming: Low-Latency Voice Chat Solutions in 2025](https://medium.com/@justin.edgewoods/voip-for-gaming-low-latency-voice-chat-solutions-in-2025-03bd080fda2e)
- [TeamSpeak vs Discord Comparison](https://kommandotech.com/guides/teamspeak-vs-discord/)
- [Mumble vs TeamSpeak Comparison](https://rigorousthemes.com/blog/mumble-vs-teamspeak-best-voip-for-gamers/)
- [VoIP Delay, Jitter, and Packet Loss Impact](https://blog.voipoffice.com/the-impact-of-delay-jitter-and-packet-loss-on-voip-calls/)
- [Discord CPU Usage Community Reports](https://support.discord.com/hc/en-us/community/posts/4404012029463-Voice-Chat-Massive-CPU-Usage)
- [Discord March 2025 UI Overhaul Analysis](https://medium.com/@negi28.sumit/discords-march-2025-ui-overhaul-loved-or-hated-fff69f5eaebe)
