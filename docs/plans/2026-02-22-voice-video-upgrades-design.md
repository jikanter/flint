# Phase 24: Voice & Video Upgrades — Design Document

**Date:** 2026-02-22
**Status:** Approved

---

## Summary

Replace Flint's P2P WebRTC mesh voice chat with a server-side SFU (Selective Forwarding Unit) using ex_webrtc. Add TURN relay via Rel, RNNoise WASM noise suppression, screen sharing, camera video, video grid layout, and bandwidth-adaptive simulcast. Supports up to 25 participants per voice channel (Discord parity).

## Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| SFU library | ex_webrtc (raw) | Pure Elixir, in-process, full control over forwarding |
| TURN server | Rel | Elixir ecosystem, Docker-deployable |
| Noise suppression | RNNoise WASM | Open-source, ~80KB, AudioWorklet, client-side only |
| Integration level | Raw GenServers | Full control over simulcast, speaking detection, custom routing |
| Screen sharing | Voice channels only | Natural extension of voice; simpler scope |
| Video limit | 25 participants | Discord parity; SFU + simulcast makes this feasible |
| Migration | SFU-only (no P2P fallback) | Single code path, consistent behavior, negligible latency cost |
| Deployment | Monolithic (in-process) | SFU GenServers inside Phoenix app; appropriate for self-hosted scale |

## 1. SFU Architecture & Process Tree

```
ChatApp.Application
  └── ChatApp.Voice.RoomSupervisor (DynamicSupervisor)
        └── ChatApp.Voice.Room (GenServer, one per voice channel)
              └── ChatApp.Voice.PeerSupervisor (DynamicSupervisor, child of Room)
                    └── ChatApp.Voice.Peer (GenServer, one per participant)
                          └── ExWebRTC.PeerConnection (started by Peer)
```

### Module Responsibilities

- **Voice.RoomSupervisor** — Top-level DynamicSupervisor. Starts/stops Room processes on demand.
- **Voice.Room** — Manages peer registry for one voice channel. Broadcasts peer join/leave. Handles media routing: receives RTP from any Peer and fans out to all other Peers. Caps at 25 participants. Tracks active speaker for simulcast layer selection.
- **Voice.Peer** — Owns one ExWebRTC.PeerConnection. Handles signaling (offer/answer/ICE). Receives inbound RTP and forwards to Room. Receives outbound RTP from Room and sends to its PeerConnection. Manages transceiver setup.

### Lifecycle

1. User clicks "Join Voice" → LiveView calls `Room.join(channel_id, user_id, self())`
2. Room starts a Peer GenServer under PeerSupervisor
3. Peer creates an ExWebRTC.PeerConnection with ICE servers (STUN + TURN)
4. Peer generates SDP offer → Room sends to LiveView → LiveView push_events to client
5. Client responds with SDP answer → LiveView forwards to Room → Room forwards to Peer
6. ICE candidates exchanged similarly
7. Media flows: Client → PeerConnection → Peer → Room → all other Peers → their PeerConnections → other clients

Each client has exactly one PeerConnection (to the SFU), not N-1 connections to other peers.

## 2. Signaling Flow & LiveView Integration

```
Browser                    ChatLive                   Voice.Room / Voice.Peer
  |                           |                              |
  |-- "join_voice" ---------> |                              |
  |                           |-- Room.join(ch_id, user) --> |
  |                           |                              |-- start Peer GenServer
  |                           |                              |-- PeerConnection.start_link
  |                           |                              |-- create transceivers
  |                           |                              |-- PeerConnection.create_offer
  |                           |<--- {:offer, sdp} ---------- |
  |<-- push_event("sdp_offer")|                              |
  |                           |                              |
  |-- "sdp_answer" ---------> |                              |
  |                           |-- Room.answer(peer, sdp) --> |
  |                           |                              |-- set_remote_description
  |                           |                              |
  |-- "ice_candidate" ------> |                              |
  |                           |-- Room.ice(peer, cand) ----> |
  |                           |                              |-- add_ice_candidate
  |                           |                              |
  |<- push_event("ice_cand")  |<--- {:ice_candidate, c} --- |
```

### Changes to ChatLive

- Remove all P2P mesh signaling (`webrtc_signal` relay via PubSub)
- Replace with Room GenServer calls for join/leave/signal
- Presence tracking stays on `"voice:#{channel_id}"` topics (unchanged)
- Speaking detection stays client-side (FFT analysis, unchanged)
- Mute/deafen: client mutes local track + notifies Room to pause forwarding

### Renegotiation

When a new peer joins or leaves, the server adds/removes transceivers and triggers renegotiation. The Peer GenServer generates a new offer, sends it to the client via LiveView push_event, and the client responds with an answer. Queued if renegotiation is already in progress.

## 3. Video & Screen Sharing

### Media Tracks Per Participant (up to 3)

| Track | Kind | When |
|-------|------|------|
| Audio | audio | Always (when in voice channel) |
| Camera | video | User enables camera |
| Screen | video | User starts screen share |

### Transceiver Management

- On join: server creates 1 recvonly audio + 1 recvonly video (camera) + 1 recvonly video (screen)
- For each other peer in the room: server creates sendonly transceivers to forward their streams
- Camera/screen enable: client replaces track on existing transceiver (no renegotiation if pre-allocated)

### Video Grid Layout Modes

| Participants | Layout | Behavior |
|-------------|--------|----------|
| 1-4 | Equal grid (2x2 max) | All participants equal size |
| 5-9 | Grid (3x3 max) | All participants visible |
| 10-25 | Speaker + grid | Active speaker large, others in small tiles with scroll |
| Screen share active | Presenter view | Shared screen fills main area, participants in sidebar strip |

Active speaker detection reuses existing FFT-based speaking detection via Presence updates.

## 4. Simulcast & Bandwidth Adaptation

### Client-Side Encoding Layers

| Layer | RID | Resolution | Max Bitrate |
|-------|-----|-----------|-------------|
| High | "h" | 1280x720 | 1500 kbps |
| Medium | "m" | 640x360 | 600 kbps |
| Low | "l" | 320x180 | 300 kbps |

### Server-Side Layer Selection (Room GenServer)

```
For each viewer, for each sender's video track:
  if sender is active speaker AND viewer has them in focus:
    forward "h" (high) layer
  else if viewer's grid shows sender as visible tile:
    forward "m" (medium) for ≤9 participants
    forward "l" (low) for 10+ participants
  else (sender is off-screen / hidden):
    forward nothing (pause)
```

### Layer Switching Mechanics

- Uses ExWebRTC.RTP.Munger to rewrite RTP sequence numbers/timestamps for smooth playback
- On switch: send PLI to sender to request keyframe on target layer
- Wait for keyframe before switching munger to new layer

Audio: no simulcast needed (Opus ~32-64 kbps, always full quality).
Screen share: single layer, no simulcast (2500 kbps cap).

## 5. TURN (Rel) & ICE Configuration

### Rel Deployment

Run as a Docker container alongside the Phoenix app. Provides STUN + TURN on UDP/TCP.

### Configuration Flow

1. Phoenix reads TURN config from environment variables
2. On voice join: generates short-lived TURN credentials (shared secret)
3. Passes ICE servers to both ExWebRTC.PeerConnection (server-side) and client (push_event)

### ICE Server Config

```elixir
ice_servers = [
  %{urls: "stun:#{turn_host}:3478"},
  %{
    urls: ["turn:#{turn_host}:3478?transport=udp", "turn:#{turn_host}:3478?transport=tcp"],
    username: generated_username,
    credential: generated_credential
  }
]
```

### Environment Variables

| Variable | Purpose | Example |
|----------|---------|---------|
| TURN_HOST | Rel server hostname/IP | turn.flint.local |
| TURN_PORT | TURN port | 3478 |
| TURN_SECRET | Shared secret for credential generation | supersecretkey |

Fallback: if TURN env vars absent, fall back to STUN-only (Google's public STUN) for development.

Server-side ICE ports: `ice_port_range: 50_000..60_000` in PeerConnection options.

## 6. RNNoise WASM Noise Suppression

### Audio Pipeline (Per Client)

```
getUserMedia (raw mic)
  → MediaStreamSource
  → AudioWorkletNode (RNNoise processor)
  → MediaStreamDestination (cleaned audio)
  → pc.addTrack(cleanedTrack)   ← sent to SFU

  (branch from MediaStreamSource for speaking detection)
  → AnalyserNode (existing FFT VAD, unchanged)
```

### Implementation

- **WASM binary:** `rnnoise.wasm` (~80KB) in `priv/static/assets/`
- **AudioWorklet processor:** `rnnoise-processor.js` in `assets/js/`
- **Frame size:** 480 samples (10ms at 48kHz, RNNoise native)
- **Toggle:** User enable/disable via voice controls button
- **VAD bonus:** RNNoise returns voice probability (0.0-1.0) per frame, can augment FFT-based speaking detection
- **Loading:** Lazy — WASM + worklet loaded only on voice join + noise suppression enable

### Validation

"User should be able to eat while talking and eating noise is cancelled out." RNNoise is trained on noise samples including chewing, typing, and ambient sounds overlaid with speech.

## 7. Client-Side Changes (VoiceChat Hook Rewrite)

### Core Change

One PeerConnection to the server instead of N-1 to peers.

| Responsibility | Current (P2P) | New (SFU) |
|---------------|---------------|-----------|
| PeerConnections | N-1 (one per peer) | 1 (to server) |
| Signaling | Relay for each peer | Single exchange with server |
| Track management | addTrack to each PC | addTrack once; server handles fan-out |
| Remote streams | ontrack per peer | ontrack from server, map to peer via metadata |
| Camera toggle | N/A | replaceTrack on existing transceiver |
| Screen share | N/A | getDisplayMedia → replaceTrack |
| Noise suppression | N/A | AudioWorklet pipeline, toggle |

### New UI Controls (Voice Bar)

- Camera toggle (on/off)
- Screen share toggle (on/off)
- Noise suppression toggle (on/off)
- Existing: mute, deafen, disconnect, volume sliders

### Video DOM

`<video>` elements per participant. Map of `peerId → { audioTrack, videoTrack, screenTrack }`. CSS Grid layout with Tailwind, mode switching based on participant count and screen share state.

### Hook Size

~400-500 lines (up from ~200). Still cohesive as single colocated hook.

## Dependencies

### Hex Packages (new)

```elixir
{:ex_webrtc, "~> 0.15.0"}  # Pulls in ex_ice, ex_dtls, ex_libsrtp, ex_rtcp, ex_rtp, ex_sdp
```

### Static Assets (new)

- `priv/static/assets/rnnoise.wasm` (~80KB)
- `assets/js/rnnoise-processor.js` (AudioWorklet)

### Infrastructure (new, optional)

- Rel TURN server (Docker container) — optional for development, recommended for production
- UDP port range 50000-60000 open on server for ICE
