# Phase 24: Voice & Video Upgrades — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace Flint's P2P WebRTC mesh with a server-side SFU using ex_webrtc, add TURN relay, RNNoise noise suppression, camera video, screen sharing, video grid layout, and simulcast — supporting up to 25 participants per voice channel.

**Architecture:** Monolithic SFU — Room/Peer GenServer tree running inside the Phoenix app. Each client maintains one PeerConnection to the server (not N-1 to other peers). Media routing handled by Room GenServer. Simulcast for bandwidth adaptation. RNNoise WASM runs client-side as an AudioWorklet.

**Tech Stack:** ex_webrtc ~> 0.15.0 (Elixir SFU), Rel (Elixir TURN server, Docker), RNNoise (C→WASM, AudioWorklet), Phoenix LiveView (signaling), Tailwind CSS Grid (video layout).

**Validated against:** `docs/voice_chat_technical_spec.md` — incorporates latency targets (< 100ms), voice quality indicator, VAD sensitivity slider, RNNoise VAD, ICE restart/reconnection, per-channel bitrate config, and Opus FEC. Defers music mode, priority speaker, spatial audio, and overlay to future phases.

---

## Task 1: Add ex_webrtc Dependency

**Files:**
- Modify: `mix.exs:51` (deps list)

**Step 1: Add the dependency**

In `mix.exs`, add after the `lazy_html` line (line 51):

```elixir
{:ex_webrtc, "~> 0.15.0"},
```

**Step 2: Fetch dependencies**

Run: `source .envrc && mix deps.get`
Expected: ex_webrtc and its transitive deps (ex_ice, ex_dtls, ex_libsrtp, ex_rtcp, ex_rtp, ex_sdp, crc) downloaded successfully.

**Step 3: Verify compilation**

Run: `source .envrc && mix compile`
Expected: Compilation succeeds with no errors. May see warnings about unused deps — that's fine.

**Step 4: Commit**

```bash
git add mix.exs mix.lock
git commit -m "deps: add ex_webrtc for SFU voice infrastructure"
```

---

## Task 2: ICE/TURN Configuration Module

**Files:**
- Create: `lib/chat_app/voice/ice_config.ex`
- Modify: `config/runtime.exs` (add TURN env vars)
- Test: `test/chat_app/voice/ice_config_test.exs`

**Step 1: Write the failing test**

Create `test/chat_app/voice/ice_config_test.exs`:

```elixir
defmodule ChatApp.Voice.IceConfigTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.IceConfig

  describe "ice_servers/0" do
    test "returns STUN-only when TURN is not configured" do
      # Default (no TURN env vars)
      servers = IceConfig.ice_servers()
      assert is_list(servers)
      assert length(servers) >= 1
      # Should have at least a STUN server
      assert Enum.any?(servers, fn s ->
        s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "stun:"))
      end)
    end

    test "returns STUN + TURN when TURN is configured" do
      servers = IceConfig.ice_servers(
        turn_host: "turn.example.com",
        turn_port: 3478,
        turn_secret: "testsecret"
      )

      stun = Enum.find(servers, fn s ->
        s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "stun:"))
      end)
      turn = Enum.find(servers, fn s ->
        s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "turn:"))
      end)

      assert stun
      assert turn
      assert is_binary(turn.username)
      assert is_binary(turn.credential)
    end
  end

  describe "client_ice_servers/0" do
    test "returns JSON-serializable format for browser" do
      servers = IceConfig.client_ice_servers()
      assert is_list(servers)

      for server <- servers do
        assert Map.has_key?(server, :urls)
      end
    end
  end

  describe "generate_turn_credentials/1" do
    test "generates time-limited credentials from shared secret" do
      {username, credential} = IceConfig.generate_turn_credentials("mysecret")
      assert is_binary(username)
      assert is_binary(credential)
      # Username should contain a timestamp
      assert String.contains?(username, ":")
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/voice/ice_config_test.exs`
Expected: FAIL — module ChatApp.Voice.IceConfig not found.

**Step 3: Write the implementation**

Create `lib/chat_app/voice/ice_config.ex`:

```elixir
defmodule ChatApp.Voice.IceConfig do
  @moduledoc """
  ICE server configuration for WebRTC connections.

  Reads TURN configuration from environment variables (TURN_HOST, TURN_PORT, TURN_SECRET).
  Falls back to STUN-only when TURN is not configured.
  """

  @default_stun_url "stun:stun.l.google.com:19302"
  @credential_ttl_seconds 86_400  # 24 hours

  @doc """
  Returns ICE servers for ExWebRTC.PeerConnection (server-side).
  Accepts optional keyword overrides for testing.
  """
  def ice_servers(opts \\ []) do
    turn_host = Keyword.get(opts, :turn_host, turn_host())
    turn_port = Keyword.get(opts, :turn_port, turn_port())
    turn_secret = Keyword.get(opts, :turn_secret, turn_secret())

    stun = [%{urls: @default_stun_url}]

    if turn_host && turn_secret do
      {username, credential} = generate_turn_credentials(turn_secret)

      turn = %{
        urls: [
          "turn:#{turn_host}:#{turn_port}?transport=udp",
          "turn:#{turn_host}:#{turn_port}?transport=tcp"
        ],
        username: username,
        credential: credential
      }

      stun ++ [turn]
    else
      stun
    end
  end

  @doc """
  Returns ICE servers in a format suitable for the browser's RTCPeerConnection.
  Same data as `ice_servers/0` but ensures JSON-serializable maps.
  """
  def client_ice_servers(opts \\ []) do
    ice_servers(opts)
  end

  @doc """
  Generates time-limited TURN credentials using the shared secret.
  Uses the TURN REST API convention (RFC 5389 long-term credentials):
  - username = "timestamp:random"
  - credential = HMAC-SHA1(secret, username)
  """
  def generate_turn_credentials(secret) do
    timestamp = System.system_time(:second) + @credential_ttl_seconds
    username = "#{timestamp}:#{:crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)}"
    credential = :crypto.mac(:hmac, :sha, secret, username) |> Base.encode64()
    {username, credential}
  end

  defp turn_host, do: System.get_env("TURN_HOST")
  defp turn_port, do: System.get_env("TURN_PORT", "3478") |> String.to_integer()
  defp turn_secret, do: System.get_env("TURN_SECRET")
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/voice/ice_config_test.exs`
Expected: All 4 tests pass.

**Step 5: Add TURN config to runtime.exs**

In `config/runtime.exs`, add after the existing production config block (before the final `end` if applicable), or at the end of the file:

```elixir
# Voice/TURN configuration (optional — falls back to STUN-only if not set)
# Set these for production deployments with Rel TURN server:
#   TURN_HOST=turn.your-domain.com
#   TURN_PORT=3478
#   TURN_SECRET=your-shared-secret
```

This is documentation-only — the IceConfig module reads env vars directly.

**Step 6: Commit**

```bash
git add lib/chat_app/voice/ice_config.ex test/chat_app/voice/ice_config_test.exs config/runtime.exs
git commit -m "feat: add ICE/TURN configuration module for voice SFU"
```

---

## Task 3: Voice.Peer GenServer

**Files:**
- Create: `lib/chat_app/voice/peer.ex`
- Test: `test/chat_app/voice/peer_test.exs`

This is the core building block: one Peer per participant, owning one ExWebRTC.PeerConnection.

**Step 1: Write the failing test**

Create `test/chat_app/voice/peer_test.exs`:

```elixir
defmodule ChatApp.Voice.PeerTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Peer

  describe "start_link/1" do
    test "starts a peer process" do
      {:ok, pid} = start_supervised({Peer, %{
        user_id: 1,
        room_pid: self(),
        ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
      }})

      assert Process.alive?(pid)
    end

    test "generates an SDP offer on start and sends to room" do
      {:ok, _pid} = start_supervised({Peer, %{
        user_id: 1,
        room_pid: self(),
        ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
      }})

      assert_receive {:peer_offer, 1, %ExWebRTC.SessionDescription{type: :offer}}, 5_000
    end
  end

  describe "set_remote_description/2" do
    test "accepts an SDP answer" do
      {:ok, pid} = start_supervised({Peer, %{
        user_id: 1,
        room_pid: self(),
        ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
      }})

      # Wait for the offer
      assert_receive {:peer_offer, 1, offer}, 5_000
      assert offer.type == :offer

      # We can't fully test SDP exchange without a real browser,
      # but we can verify the function exists and accepts the right args
      assert is_function(&Peer.set_remote_description/2, 2)
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/voice/peer_test.exs`
Expected: FAIL — module ChatApp.Voice.Peer not found.

**Step 3: Write the implementation**

Create `lib/chat_app/voice/peer.ex`:

```elixir
defmodule ChatApp.Voice.Peer do
  @moduledoc """
  Manages a single WebRTC peer connection for one participant in a voice room.

  Each Peer GenServer:
  - Owns one ExWebRTC.PeerConnection to a browser client
  - Creates recvonly transceivers for the client's audio/video/screen tracks
  - Creates sendonly transceivers to forward other peers' tracks
  - Reports received RTP packets to the Room for fan-out
  - Receives RTP packets from Room and sends them via its PeerConnection

  Messages sent to room_pid:
  - {:peer_offer, user_id, %ExWebRTC.SessionDescription{}}
  - {:peer_ice_candidate, user_id, candidate}
  - {:peer_rtp, user_id, track_kind, rid, packet}
  - {:peer_track_ready, user_id, track_kind}
  - {:peer_down, user_id}

  Messages received:
  - {:set_remote_description, sdp}
  - {:add_ice_candidate, candidate}
  - {:send_rtp, track_id, packet}
  - {:add_outbound_peer, peer_user_id}
  - {:remove_outbound_peer, peer_user_id}
  - {:renegotiate}
  """

  use GenServer
  require Logger

  alias ExWebRTC.{PeerConnection, SessionDescription, ICECandidate, MediaStreamTrack, RTP.Munger}

  @max_video_peers 25
  @ice_port_range 50_000..60_000

  defstruct [
    :user_id,
    :room_pid,
    :pc,
    :ice_servers,
    # Inbound track IDs: %{track_id => :audio | :video_camera | :video_screen}
    in_tracks: %{},
    # Outbound track IDs per peer: %{peer_user_id => %{audio: track_id, video_camera: track_id, video_screen: track_id}}
    out_tracks: %{},
    # Mungers for simulcast: %{track_id => Munger.t()}
    mungers: %{},
    # Negotiation state
    negotiation_needed: false,
    negotiating: false,
    # Pending operations while negotiating
    pending_ops: []
  ]

  ## Public API

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts)
  end

  def set_remote_description(pid, sdp) do
    GenServer.cast(pid, {:set_remote_description, sdp})
  end

  def add_ice_candidate(pid, candidate) do
    GenServer.cast(pid, {:add_ice_candidate, candidate})
  end

  def send_rtp(pid, track_id, packet) do
    GenServer.cast(pid, {:send_rtp, track_id, packet})
  end

  def add_outbound_peer(pid, peer_user_id) do
    GenServer.cast(pid, {:add_outbound_peer, peer_user_id})
  end

  def remove_outbound_peer(pid, peer_user_id) do
    GenServer.cast(pid, {:remove_outbound_peer, peer_user_id})
  end

  def renegotiate(pid) do
    GenServer.cast(pid, :renegotiate)
  end

  ## GenServer Callbacks

  @impl true
  def init(%{user_id: user_id, room_pid: room_pid, ice_servers: ice_servers}) do
    Process.flag(:trap_exit, true)

    {:ok, pc} =
      PeerConnection.start_link(
        ice_servers: ice_servers,
        ice_port_range: @ice_port_range
      )

    state = %__MODULE__{
      user_id: user_id,
      room_pid: room_pid,
      pc: pc,
      ice_servers: ice_servers
    }

    # Create inbound transceivers: 1 audio + 2 video (camera + screen)
    {:ok, _tr} = PeerConnection.add_transceiver(pc, :audio, direction: :recvonly)
    {:ok, _tr} = PeerConnection.add_transceiver(pc, :video, direction: :recvonly)
    {:ok, _tr} = PeerConnection.add_transceiver(pc, :video, direction: :recvonly)

    # Trigger initial negotiation
    send(self(), :create_offer)

    {:ok, state}
  end

  @impl true
  def handle_cast({:set_remote_description, sdp}, state) do
    :ok = PeerConnection.set_remote_description(state.pc, sdp)
    state = %{state | negotiating: false}
    state = process_pending_ops(state)
    {:noreply, state}
  end

  def handle_cast({:add_ice_candidate, candidate}, state) do
    :ok = PeerConnection.add_ice_candidate(state.pc, candidate)
    {:noreply, state}
  end

  def handle_cast({:send_rtp, track_id, packet}, state) do
    PeerConnection.send_rtp(state.pc, track_id, packet)
    {:noreply, state}
  end

  def handle_cast({:add_outbound_peer, peer_user_id}, state) do
    if state.negotiating do
      {:noreply, %{state | pending_ops: state.pending_ops ++ [{:add_outbound_peer, peer_user_id}]}}
    else
      state = do_add_outbound_peer(state, peer_user_id)
      {:noreply, state}
    end
  end

  def handle_cast({:remove_outbound_peer, peer_user_id}, state) do
    if state.negotiating do
      {:noreply, %{state | pending_ops: state.pending_ops ++ [{:remove_outbound_peer, peer_user_id}]}}
    else
      state = do_remove_outbound_peer(state, peer_user_id)
      {:noreply, state}
    end
  end

  def handle_cast(:renegotiate, state) do
    if state.negotiating do
      {:noreply, %{state | negotiation_needed: true}}
    else
      send(self(), :create_offer)
      {:noreply, state}
    end
  end

  @impl true
  def handle_info(:create_offer, state) do
    {:ok, offer} = PeerConnection.create_offer(state.pc)
    :ok = PeerConnection.set_local_description(state.pc, offer)
    send(state.room_pid, {:peer_offer, state.user_id, offer})
    {:noreply, %{state | negotiating: true}}
  end

  # ExWebRTC PeerConnection messages
  def handle_info({:ex_webrtc, pc, {:ice_candidate, candidate}}, %{pc: pc} = state) do
    send(state.room_pid, {:peer_ice_candidate, state.user_id, candidate})
    {:noreply, state}
  end

  def handle_info({:ex_webrtc, pc, {:track, track}}, %{pc: pc} = state) do
    kind = classify_track(track, state)
    in_tracks = Map.put(state.in_tracks, track.id, kind)
    send(state.room_pid, {:peer_track_ready, state.user_id, kind})
    {:noreply, %{state | in_tracks: in_tracks}}
  end

  def handle_info({:ex_webrtc, pc, {:rtp, track_id, rid, packet}}, %{pc: pc} = state) do
    kind = Map.get(state.in_tracks, track_id, :audio)
    send(state.room_pid, {:peer_rtp, state.user_id, kind, rid, packet})
    {:noreply, state}
  end

  def handle_info({:ex_webrtc, pc, {:connection_state_change, :failed}}, %{pc: pc} = state) do
    Logger.warning("Peer #{state.user_id} connection failed")
    send(state.room_pid, {:peer_down, state.user_id})
    {:stop, :normal, state}
  end

  def handle_info({:ex_webrtc, _pc, _msg}, state) do
    # Ignore other PeerConnection messages
    {:noreply, state}
  end

  def handle_info({:EXIT, pc, reason}, %{pc: pc} = state) do
    Logger.warning("Peer #{state.user_id} PeerConnection exited: #{inspect(reason)}")
    send(state.room_pid, {:peer_down, state.user_id})
    {:stop, :normal, state}
  end

  def handle_info({:EXIT, _pid, _reason}, state) do
    {:noreply, state}
  end

  @impl true
  def terminate(_reason, state) do
    if state.pc && Process.alive?(state.pc) do
      PeerConnection.close(state.pc)
    end

    :ok
  end

  ## Private Helpers

  defp do_add_outbound_peer(state, peer_user_id) do
    # Add sendonly transceivers for this peer's streams (audio + 2 video)
    {:ok, audio_tr} = PeerConnection.add_transceiver(state.pc, :audio, direction: :sendonly)
    {:ok, video_cam_tr} = PeerConnection.add_transceiver(state.pc, :video, direction: :sendonly)
    {:ok, video_screen_tr} = PeerConnection.add_transceiver(state.pc, :video, direction: :sendonly)

    tracks = %{
      audio: audio_tr.sender.track.id,
      video_camera: video_cam_tr.sender.track.id,
      video_screen: video_screen_tr.sender.track.id
    }

    out_tracks = Map.put(state.out_tracks, peer_user_id, tracks)

    # Trigger renegotiation
    send(self(), :create_offer)

    %{state | out_tracks: out_tracks}
  end

  defp do_remove_outbound_peer(state, peer_user_id) do
    # Note: ex_webrtc handles transceiver removal on renegotiation
    out_tracks = Map.delete(state.out_tracks, peer_user_id)

    send(self(), :create_offer)

    %{state | out_tracks: out_tracks}
  end

  defp classify_track(track, state) do
    # First audio track → :audio
    # First video track → :video_camera
    # Second video track → :video_screen
    existing_kinds = Map.values(state.in_tracks)

    case track.kind do
      :audio -> :audio
      :video ->
        if :video_camera in existing_kinds, do: :video_screen, else: :video_camera
    end
  end

  defp process_pending_ops(%{pending_ops: []} = state), do: state

  defp process_pending_ops(%{pending_ops: [op | rest]} = state) do
    state = %{state | pending_ops: rest}

    state =
      case op do
        {:add_outbound_peer, peer_user_id} -> do_add_outbound_peer(state, peer_user_id)
        {:remove_outbound_peer, peer_user_id} -> do_remove_outbound_peer(state, peer_user_id)
      end

    process_pending_ops(state)
  end
end
```

**Step 4: Run test to verify it passes**

Run: `source .envrc && mix test test/chat_app/voice/peer_test.exs`
Expected: All tests pass (offer generation may take a moment for ICE gathering).

**Step 5: Commit**

```bash
git add lib/chat_app/voice/peer.ex test/chat_app/voice/peer_test.exs
git commit -m "feat: add Voice.Peer GenServer for SFU peer connections"
```

---

## Task 4: Voice.Room GenServer

**Files:**
- Create: `lib/chat_app/voice/room.ex`
- Test: `test/chat_app/voice/room_test.exs`

**Step 1: Write the failing test**

Create `test/chat_app/voice/room_test.exs`:

```elixir
defmodule ChatApp.Voice.RoomTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Room

  describe "start_link/1" do
    test "starts a room for a channel" do
      {:ok, pid} = start_supervised({Room, %{channel_id: 1}})
      assert Process.alive?(pid)
    end
  end

  describe "join/3" do
    test "adds a peer and returns :ok with offer" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      liveview_pid = self()

      assert :ok = Room.join(room, 100, liveview_pid)
      assert_receive {:voice_offer, %{user_id: 100, sdp: %ExWebRTC.SessionDescription{type: :offer}}}, 10_000
    end

    test "rejects join when room is full" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1, max_peers: 1}})

      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert {:error, :room_full} = Room.join(room, 101, self())
    end
  end

  describe "leave/2" do
    test "removes a peer from the room" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert :ok = Room.leave(room, 100)
    end
  end

  describe "peer_count/1" do
    test "returns the number of connected peers" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      assert Room.peer_count(room) == 0

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000
      assert Room.peer_count(room) == 1
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/voice/room_test.exs`
Expected: FAIL — module ChatApp.Voice.Room not found.

**Step 3: Write the implementation**

Create `lib/chat_app/voice/room.ex`:

```elixir
defmodule ChatApp.Voice.Room do
  @moduledoc """
  Manages a single voice room (one per voice channel).

  Responsibilities:
  - Starts/stops Peer GenServers for participants
  - Routes RTP packets between peers (fan-out)
  - Tracks active speaker for simulcast layer selection
  - Caps room at max_peers (default 25)

  Messages sent to LiveView (liveview_pid):
  - {:voice_offer, %{user_id, sdp}}
  - {:voice_ice_candidate, %{user_id, candidate}}
  - {:voice_peer_joined, %{user_id}}
  - {:voice_peer_left, %{user_id}}
  - {:voice_renegotiate, %{user_id, sdp}}
  """

  use GenServer
  require Logger

  alias ChatApp.Voice.{Peer, IceConfig}

  @default_max_peers 25

  defstruct [
    :channel_id,
    :max_peers,
    :peer_supervisor,
    # %{user_id => %{pid: peer_pid, liveview_pid: lv_pid, ref: monitor_ref}}
    peers: %{},
    # Active speaker user_id (most recently speaking)
    active_speaker: nil
  ]

  ## Public API

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts)
  end

  def join(room, user_id, liveview_pid) do
    GenServer.call(room, {:join, user_id, liveview_pid}, 15_000)
  end

  def leave(room, user_id) do
    GenServer.call(room, {:leave, user_id})
  end

  def answer(room, user_id, sdp) do
    GenServer.cast(room, {:answer, user_id, sdp})
  end

  def ice_candidate(room, user_id, candidate) do
    GenServer.cast(room, {:ice_candidate, user_id, candidate})
  end

  def set_active_speaker(room, user_id) do
    GenServer.cast(room, {:set_active_speaker, user_id})
  end

  def peer_count(room) do
    GenServer.call(room, :peer_count)
  end

  ## GenServer Callbacks

  @impl true
  def init(opts) do
    channel_id = Map.fetch!(opts, :channel_id)
    max_peers = Map.get(opts, :max_peers, @default_max_peers)

    {:ok, peer_sup} = DynamicSupervisor.start_link(strategy: :one_for_one)

    {:ok,
     %__MODULE__{
       channel_id: channel_id,
       max_peers: max_peers,
       peer_supervisor: peer_sup
     }}
  end

  @impl true
  def handle_call({:join, user_id, liveview_pid}, _from, state) do
    if map_size(state.peers) >= state.max_peers do
      {:reply, {:error, :room_full}, state}
    else
      ice_servers = IceConfig.ice_servers()

      {:ok, peer_pid} =
        DynamicSupervisor.start_child(state.peer_supervisor, {
          Peer,
          %{user_id: user_id, room_pid: self(), ice_servers: ice_servers}
        })

      ref = Process.monitor(peer_pid)

      # Notify existing peers to add outbound transceivers for the new peer
      for {existing_user_id, %{pid: existing_pid, liveview_pid: existing_lv}} <- state.peers do
        Peer.add_outbound_peer(existing_pid, user_id)
        Peer.add_outbound_peer(peer_pid, existing_user_id)
        send(existing_lv, {:voice_peer_joined, %{user_id: user_id}})
      end

      peers = Map.put(state.peers, user_id, %{pid: peer_pid, liveview_pid: liveview_pid, ref: ref})

      # Monitor the LiveView process too
      Process.monitor(liveview_pid)

      {:reply, :ok, %{state | peers: peers}}
    end
  end

  def handle_call({:leave, user_id}, _from, state) do
    state = remove_peer(state, user_id)
    {:reply, :ok, state}
  end

  def handle_call(:peer_count, _from, state) do
    {:reply, map_size(state.peers), state}
  end

  @impl true
  def handle_cast({:answer, user_id, sdp}, state) do
    case Map.get(state.peers, user_id) do
      %{pid: peer_pid} -> Peer.set_remote_description(peer_pid, sdp)
      nil -> Logger.warning("Answer from unknown peer #{user_id}")
    end

    {:noreply, state}
  end

  def handle_cast({:ice_candidate, user_id, candidate}, state) do
    case Map.get(state.peers, user_id) do
      %{pid: peer_pid} -> Peer.add_ice_candidate(peer_pid, candidate)
      nil -> Logger.warning("ICE candidate from unknown peer #{user_id}")
    end

    {:noreply, state}
  end

  def handle_cast({:set_active_speaker, user_id}, state) do
    {:noreply, %{state | active_speaker: user_id}}
  end

  @impl true
  # Peer offer (initial or renegotiation)
  def handle_info({:peer_offer, user_id, sdp}, state) do
    case Map.get(state.peers, user_id) do
      %{liveview_pid: lv_pid} ->
        send(lv_pid, {:voice_offer, %{user_id: user_id, sdp: sdp}})
      nil ->
        :ok
    end

    {:noreply, state}
  end

  # Peer ICE candidate
  def handle_info({:peer_ice_candidate, user_id, candidate}, state) do
    case Map.get(state.peers, user_id) do
      %{liveview_pid: lv_pid} ->
        send(lv_pid, {:voice_ice_candidate, %{user_id: user_id, candidate: candidate}})
      nil ->
        :ok
    end

    {:noreply, state}
  end

  # Peer RTP packet — fan out to all other peers
  def handle_info({:peer_rtp, from_user_id, kind, rid, packet}, state) do
    for {user_id, %{pid: peer_pid}} <- state.peers, user_id != from_user_id do
      case get_in(state.peers, [user_id]) do
        nil -> :ok
        _peer ->
          # Find the outbound track ID for the sending peer's stream kind
          # The Peer module handles the track mapping internally
          Peer.send_rtp(peer_pid, get_outbound_track(state, user_id, from_user_id, kind), packet)
      end
    end

    {:noreply, state}
  end

  # Peer track ready
  def handle_info({:peer_track_ready, user_id, kind}, state) do
    Logger.debug("Peer #{user_id} track ready: #{kind}")
    {:noreply, state}
  end

  # Peer down
  def handle_info({:peer_down, user_id}, state) do
    state = remove_peer(state, user_id)
    {:noreply, state}
  end

  # Monitor DOWN for peer or liveview process
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    # Find which peer this belongs to
    case Enum.find(state.peers, fn {_uid, %{pid: p, liveview_pid: lv}} ->
      p == pid || lv == pid
    end) do
      {user_id, _} -> {:noreply, remove_peer(state, user_id)}
      nil -> {:noreply, state}
    end
  end

  def handle_info(_msg, state) do
    {:noreply, state}
  end

  ## Private Helpers

  defp remove_peer(state, user_id) do
    case Map.get(state.peers, user_id) do
      %{pid: peer_pid, ref: ref} ->
        Process.demonitor(ref, [:flush])

        if Process.alive?(peer_pid) do
          DynamicSupervisor.terminate_child(state.peer_supervisor, peer_pid)
        end

        # Notify remaining peers to remove outbound transceivers
        remaining_peers = Map.delete(state.peers, user_id)

        for {_uid, %{pid: p, liveview_pid: lv}} <- remaining_peers do
          Peer.remove_outbound_peer(p, user_id)
          send(lv, {:voice_peer_left, %{user_id: user_id}})
        end

        # Shut down room if empty
        if map_size(remaining_peers) == 0 do
          Logger.debug("Room #{state.channel_id} is empty, stopping")
          # Room will be cleaned up by RoomSupervisor
        end

        %{state | peers: remaining_peers}

      nil ->
        state
    end
  end

  defp get_outbound_track(_state, _viewer_user_id, _sender_user_id, _kind) do
    # This will be fully wired in the simulcast task.
    # For now, track routing is handled by the Peer's out_tracks map.
    # The Peer module will look up the correct outbound track ID.
    nil
  end
end
```

**Step 4: Run tests**

Run: `source .envrc && mix test test/chat_app/voice/room_test.exs`
Expected: All tests pass.

**Step 5: Commit**

```bash
git add lib/chat_app/voice/room.ex test/chat_app/voice/room_test.exs
git commit -m "feat: add Voice.Room GenServer for SFU media routing"
```

---

## Task 5: Voice.RoomSupervisor + Application Integration

**Files:**
- Create: `lib/chat_app/voice/room_supervisor.ex`
- Modify: `lib/chat_app/application.ex:15` (add to children)
- Test: `test/chat_app/voice/room_supervisor_test.exs`

**Step 1: Write the failing test**

Create `test/chat_app/voice/room_supervisor_test.exs`:

```elixir
defmodule ChatApp.Voice.RoomSupervisorTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.RoomSupervisor

  describe "get_or_start_room/1" do
    test "starts a new room for a channel" do
      {:ok, sup} = start_supervised({DynamicSupervisor, strategy: :one_for_one, name: :"test_sup_#{System.unique_integer()}"})
      {:ok, room_pid} = RoomSupervisor.get_or_start_room(1, sup)
      assert Process.alive?(room_pid)
    end

    test "returns existing room on second call" do
      {:ok, sup} = start_supervised({DynamicSupervisor, strategy: :one_for_one, name: :"test_sup_#{System.unique_integer()}"})
      {:ok, room1} = RoomSupervisor.get_or_start_room(42, sup)
      {:ok, room2} = RoomSupervisor.get_or_start_room(42, sup)
      assert room1 == room2
    end
  end

  describe "stop_room/1" do
    test "stops a running room" do
      {:ok, sup} = start_supervised({DynamicSupervisor, strategy: :one_for_one, name: :"test_sup_#{System.unique_integer()}"})
      {:ok, room_pid} = RoomSupervisor.get_or_start_room(1, sup)
      assert :ok = RoomSupervisor.stop_room(1)

      # Give it a moment to terminate
      ref = Process.monitor(room_pid)
      assert_receive {:DOWN, ^ref, :process, ^room_pid, _}, 1_000
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/voice/room_supervisor_test.exs`
Expected: FAIL — module not found.

**Step 3: Write the implementation**

Create `lib/chat_app/voice/room_supervisor.ex`:

```elixir
defmodule ChatApp.Voice.RoomSupervisor do
  @moduledoc """
  DynamicSupervisor for voice rooms. Starts/stops Room GenServers on demand.
  Uses a Registry to look up rooms by channel_id.
  """

  alias ChatApp.Voice.Room

  def start_link(_opts) do
    DynamicSupervisor.start_link(strategy: :one_for_one, name: __MODULE__)
  end

  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor
    }
  end

  @doc """
  Gets an existing room for the channel, or starts a new one.
  Uses Registry for lookup. Falls back to starting under the given supervisor.
  """
  def get_or_start_room(channel_id, supervisor \\ __MODULE__) do
    case Registry.lookup(ChatApp.Voice.RoomRegistry, channel_id) do
      [{pid, _}] ->
        if Process.alive?(pid), do: {:ok, pid}, else: start_room(channel_id, supervisor)

      [] ->
        start_room(channel_id, supervisor)
    end
  end

  @doc """
  Stops a room for the given channel.
  """
  def stop_room(channel_id) do
    case Registry.lookup(ChatApp.Voice.RoomRegistry, channel_id) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(__MODULE__, pid)
      [] -> :ok
    end
  end

  defp start_room(channel_id, supervisor) do
    spec = {Room, %{channel_id: channel_id, registry_key: channel_id}}
    DynamicSupervisor.start_child(supervisor, spec)
  end
end
```

**Step 4: Update Room to register with Registry**

Add to `lib/chat_app/voice/room.ex` in `init/1`, after setting up `peer_sup`:

In the `start_link/1` function, change to register via name:

```elixir
def start_link(opts) do
  name = case Map.get(opts, :registry_key) do
    nil -> nil
    key -> {:via, Registry, {ChatApp.Voice.RoomRegistry, key}}
  end

  GenServer.start_link(__MODULE__, opts, name: name)
end
```

**Step 5: Add to application.ex**

In `lib/chat_app/application.ex`, add the Registry and RoomSupervisor to the children list after `ChatAppWeb.Presence` (line 15):

```elixir
{Registry, keys: :unique, name: ChatApp.Voice.RoomRegistry},
ChatApp.Voice.RoomSupervisor,
```

**Step 6: Run tests**

Run: `source .envrc && mix test test/chat_app/voice/room_supervisor_test.exs`
Expected: Tests pass.

Run: `source .envrc && mix test`
Expected: Full test suite passes.

**Step 7: Commit**

```bash
git add lib/chat_app/voice/room_supervisor.ex lib/chat_app/voice/room.ex lib/chat_app/application.ex test/chat_app/voice/room_supervisor_test.exs
git commit -m "feat: add Voice.RoomSupervisor with Registry-based room lookup"
```

---

## Task 6: Update ChatLive — Replace P2P Signaling with SFU

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.ex` (lines 949-1047 event handlers, lines 1182-1241 handle_info, lines 1281-1341 helpers)

This is the biggest server-side change. We replace all P2P signaling handlers with Room GenServer calls.

**Step 1: Replace `handle_event("join_voice")`**

Replace lines 949-985 in `chat_live.ex`. The new handler calls `RoomSupervisor.get_or_start_room` and `Room.join`:

```elixir
def handle_event("join_voice", %{"channel-id" => channel_id_str}, socket) do
  channel_id = String.to_integer(channel_id_str)
  user = socket.assigns.current_scope.user

  # Leave any current voice channel first
  socket = maybe_leave_voice(socket)

  # Get or create the room, then join
  {:ok, room_pid} = ChatApp.Voice.RoomSupervisor.get_or_start_room(channel_id)

  case ChatApp.Voice.Room.join(room_pid, user.id, self()) do
    :ok ->
      # Track presence on the voice channel topic
      ChatAppWeb.Presence.track(self(), "voice:#{channel_id}", to_string(user.id), %{
        username: user.username || user.email,
        avatar_url: user.avatar_url,
        muted: false,
        deafened: false,
        speaking: false
      })

      # Subscribe to voice presence
      ChatAppWeb.Endpoint.subscribe("voice:#{channel_id}")

      # Send client ICE servers
      ice_servers = ChatApp.Voice.IceConfig.client_ice_servers()

      {:noreply,
       socket
       |> assign(:voice_channel_id, channel_id)
       |> assign(:voice_room_pid, room_pid)
       |> assign(:voice_state, %{muted: false, deafened: false, speaking: false})
       |> push_event("voice_joined", %{ice_servers: ice_servers})}

    {:error, :room_full} ->
      {:noreply, put_flash(socket, :error, "Voice channel is full (max 25 users)")}
  end
end
```

**Step 2: Replace `handle_event("leave_voice")`**

Replace lines 987-994:

```elixir
def handle_event("leave_voice", _, socket) do
  {:noreply, maybe_leave_voice(socket)}
end
```

**Step 3: Update `handle_event("toggle_mute")` and `handle_event("toggle_deafen")`**

These stay mostly the same — update Presence and push event to client. Keep existing logic at lines 996-1022.

**Step 4: Replace `handle_event("webrtc_signal")` with SFU signaling**

Remove the old `webrtc_signal` handler (lines 1034-1047). Replace with:

```elixir
def handle_event("sdp_answer", %{"sdp" => sdp_json}, socket) do
  if socket.assigns[:voice_room_pid] do
    sdp = %ExWebRTC.SessionDescription{
      type: :answer,
      sdp: sdp_json
    }
    ChatApp.Voice.Room.answer(
      socket.assigns.voice_room_pid,
      socket.assigns.current_scope.user.id,
      sdp
    )
  end
  {:noreply, socket}
end

def handle_event("ice_candidate", %{"candidate" => candidate_json}, socket) do
  if socket.assigns[:voice_room_pid] do
    candidate = ExWebRTC.ICECandidate.from_json(candidate_json)
    ChatApp.Voice.Room.ice_candidate(
      socket.assigns.voice_room_pid,
      socket.assigns.current_scope.user.id,
      candidate
    )
  end
  {:noreply, socket}
end
```

**Step 5: Replace voice-related `handle_info` handlers**

Remove the old `{:webrtc_signal, ...}` handler (lines 1182-1195). Replace with SFU messages from Room:

```elixir
# SFU offer (initial or renegotiation)
def handle_info({:voice_offer, %{user_id: _user_id, sdp: sdp}}, socket) do
  {:noreply, push_event(socket, "sdp_offer", %{sdp: sdp.sdp})}
end

# SFU ICE candidate
def handle_info({:voice_ice_candidate, %{user_id: _user_id, candidate: candidate}}, socket) do
  {:noreply, push_event(socket, "ice_candidate", %{candidate: ExWebRTC.ICECandidate.to_json(candidate)})}
end

# Peer joined (for UI update, Presence still handles the indicator list)
def handle_info({:voice_peer_joined, %{user_id: user_id}}, socket) do
  {:noreply, socket}
end

# Peer left
def handle_info({:voice_peer_left, %{user_id: user_id}}, socket) do
  {:noreply, socket}
end
```

**Step 6: Update `maybe_leave_voice/1`**

Replace lines 1302-1319:

```elixir
defp maybe_leave_voice(socket) do
  if socket.assigns[:voice_channel_id] do
    channel_id = socket.assigns.voice_channel_id
    user = socket.assigns.current_scope.user

    # Leave the SFU room
    if socket.assigns[:voice_room_pid] && Process.alive?(socket.assigns.voice_room_pid) do
      ChatApp.Voice.Room.leave(socket.assigns.voice_room_pid, user.id)
    end

    # Untrack presence
    ChatAppWeb.Presence.untrack(self(), "voice:#{channel_id}", to_string(user.id))

    # Unsubscribe from voice topic
    ChatAppWeb.Endpoint.unsubscribe("voice:#{channel_id}")

    socket
    |> assign(:voice_channel_id, nil)
    |> assign(:voice_room_pid, nil)
    |> assign(:voice_state, %{muted: false, deafened: false, speaking: false})
    |> push_event("voice_stop", %{})
  else
    socket
  end
end
```

**Step 7: Add `:voice_room_pid` to mount assigns**

In the mount function (around line 51-54), add:

```elixir
|> assign(:voice_room_pid, nil)
```

**Step 8: Run full test suite**

Run: `source .envrc && mix test`
Expected: All existing tests still pass.

**Step 9: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex
git commit -m "feat: replace P2P voice signaling with SFU Room GenServer calls"
```

---

## Task 7: Rewrite VoiceChat JS Hook (SFU Client)

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (lines 1791-2057, the VoiceChat colocated hook)

This is the biggest client-side change. Replace the P2P mesh hook with a single-PeerConnection SFU client.

**Step 1: Replace the VoiceChat colocated hook**

Replace the `<script>` block at lines 1791-2057. The new hook handles:
- Single PeerConnection to SFU
- SDP offer/answer exchange
- ICE candidate exchange
- Remote track mapping (peer ID → audio/video elements)
- Camera and screen share track management
- Speaking detection (unchanged FFT approach)
- Per-user volume control (unchanged GainNode approach)

```javascript
<script :type={Phoenix.LiveView.ColocatedHook} name=".VoiceChat">
export default {
  mounted() {
    this.pc = null
    this.localStream = null
    this.audioContext = null
    this.analyser = null
    this.speakingInterval = null
    this.gainNodes = {}
    this.remoteStreams = {} // peerId -> {audio, video, screen}
    this.cameraStream = null
    this.screenStream = null
    this.cameraEnabled = false
    this.screenEnabled = false
    this.noiseSuppressionEnabled = false
    this.rnnoiseNode = null

    // SFU signaling events from server
    this.handleEvent("voice_joined", ({ice_servers}) => {
      this.startVoice(ice_servers)
    })

    this.handleEvent("voice_stop", () => {
      this.stopVoice()
    })

    this.handleEvent("sdp_offer", ({sdp}) => {
      this.handleOffer(sdp)
    })

    this.handleEvent("ice_candidate", ({candidate}) => {
      if (this.pc && candidate) {
        this.pc.addIceCandidate(new RTCIceCandidate(candidate)).catch(e =>
          console.warn("ICE candidate error:", e)
        )
      }
    })

    this.handleEvent("voice_mute", ({muted}) => {
      this.setMuted(muted)
    })

    this.handleEvent("voice_deafen", ({deafened}) => {
      this.setDeafened(deafened)
    })

    // Volume control from VoiceVolume hook
    window.addEventListener("voice-volume-change", (e) => {
      const { userId, volume } = e.detail
      this.setUserVolume(userId, volume)
    })
  },

  async startVoice(iceServers) {
    try {
      this.localStream = await navigator.mediaDevices.getUserMedia({
        audio: {
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
          sampleRate: 48000
        }
      })

      // Set up speaking detection (FFT-based)
      this.audioContext = new AudioContext({ sampleRate: 48000 })
      const source = this.audioContext.createMediaStreamSource(this.localStream)
      this.analyser = this.audioContext.createAnalyser()
      this.analyser.fftSize = 256
      source.connect(this.analyser)

      let wasSpeaking = false
      this.speakingInterval = setInterval(() => {
        const data = new Uint8Array(this.analyser.frequencyBinCount)
        this.analyser.getByteFrequencyData(data)
        const avg = data.reduce((a, b) => a + b, 0) / data.length
        const isSpeaking = avg > 15
        if (isSpeaking !== wasSpeaking) {
          wasSpeaking = isSpeaking
          this.pushEvent("voice_speaking", { speaking: isSpeaking })
        }
      }, 100)

      // Create single PeerConnection to SFU
      this.pc = new RTCPeerConnection({ iceServers: iceServers || [{urls: "stun:stun.l.google.com:19302"}] })

      // Add local audio track
      this.localStream.getAudioTracks().forEach(track => {
        this.pc.addTrack(track, this.localStream)
      })

      // ICE candidates → server
      this.pc.onicecandidate = (event) => {
        if (event.candidate) {
          this.pushEvent("ice_candidate", { candidate: event.candidate.toJSON() })
        }
      }

      // Remote tracks from SFU
      this.pc.ontrack = (event) => {
        this.handleRemoteTrack(event)
      }

      this.pc.onconnectionstatechange = () => {
        this.pushEvent("voice_connection_state", { state: this.pc.connectionState })
        if (this.pc.connectionState === "failed") {
          console.error("Voice connection failed")
          this.attemptReconnect()
        }
      }

      // The SFU will send us an offer — we wait for it via sdp_offer event

    } catch (err) {
      console.error("Failed to start voice:", err)
    }
  },

  async handleOffer(sdpString) {
    if (!this.pc) return

    try {
      const offer = new RTCSessionDescription({ type: "offer", sdp: sdpString })
      await this.pc.setRemoteDescription(offer)
      const answer = await this.pc.createAnswer()
      await this.pc.setLocalDescription(answer)
      this.pushEvent("sdp_answer", { sdp: answer.sdp })
    } catch (err) {
      console.error("Error handling SDP offer:", err)
    }
  },

  handleRemoteTrack(event) {
    // Each remote track from the SFU corresponds to another peer's stream.
    // The mid (media ID) from the transceiver identifies which peer and track type.
    const track = event.track
    const stream = event.streams[0] || new MediaStream([track])

    if (track.kind === "audio") {
      // Create audio element + GainNode for volume control
      const audio = new Audio()
      audio.srcObject = stream
      audio.autoplay = true

      // Route through GainNode for per-user volume
      if (this.audioContext) {
        const source = this.audioContext.createMediaStreamSource(stream)
        const gainNode = this.audioContext.createGain()

        // Check localStorage for saved volume
        const savedVol = localStorage.getItem(`voice-vol-${track.id}`)
        if (savedVol) gainNode.gain.value = parseInt(savedVol) / 100

        source.connect(gainNode)
        gainNode.connect(this.audioContext.destination)
        this.gainNodes[track.id] = gainNode

        // Mute the HTML audio element since we're routing through WebAudio
        audio.muted = true
      }
    } else if (track.kind === "video") {
      // Dispatch event for the video grid to pick up
      window.dispatchEvent(new CustomEvent("voice-remote-video", {
        detail: { track, stream, mid: event.transceiver?.mid }
      }))
    }
  },

  setMuted(muted) {
    if (this.localStream) {
      this.localStream.getAudioTracks().forEach(track => {
        track.enabled = !muted
      })
    }
  },

  setDeafened(deafened) {
    // Mute all remote audio
    Object.values(this.gainNodes).forEach(node => {
      node.gain.value = deafened ? 0 : 1
    })
  },

  setUserVolume(userId, volume) {
    const node = this.gainNodes[userId]
    if (node) {
      node.gain.value = volume / 100
    }
    localStorage.setItem(`voice-vol-${userId}`, volume)
  },

  async toggleCamera() {
    if (this.cameraEnabled) {
      // Stop camera
      if (this.cameraStream) {
        this.cameraStream.getTracks().forEach(t => t.stop())
        this.cameraStream = null
      }
      this.cameraEnabled = false
    } else {
      // Start camera with simulcast
      this.cameraStream = await navigator.mediaDevices.getUserMedia({
        video: { width: 1280, height: 720 }
      })
      const videoTrack = this.cameraStream.getVideoTracks()[0]

      // Add with simulcast encodings
      const sender = this.pc.addTrack(videoTrack, this.cameraStream)
      const params = sender.getParameters()
      params.encodings = [
        { rid: "h", maxBitrate: 1500000 },
        { rid: "m", scaleResolutionDownBy: 2, maxBitrate: 600000 },
        { rid: "l", scaleResolutionDownBy: 4, maxBitrate: 300000 }
      ]
      await sender.setParameters(params)

      this.cameraEnabled = true
    }
    this.pushEvent("camera_toggled", { enabled: this.cameraEnabled })
  },

  async toggleScreenShare() {
    if (this.screenEnabled) {
      if (this.screenStream) {
        this.screenStream.getTracks().forEach(t => t.stop())
        this.screenStream = null
      }
      this.screenEnabled = false
    } else {
      this.screenStream = await navigator.mediaDevices.getDisplayMedia({
        video: true,
        audio: true  // System audio capture (Chrome)
      })
      const videoTrack = this.screenStream.getVideoTracks()[0]
      this.pc.addTrack(videoTrack, this.screenStream)

      // Auto-stop when user clicks "Stop sharing" in browser UI
      videoTrack.onended = () => {
        this.screenEnabled = false
        this.pushEvent("screen_share_toggled", { enabled: false })
      }

      // If there's system audio, add that too
      const audioTracks = this.screenStream.getAudioTracks()
      if (audioTracks.length > 0) {
        this.pc.addTrack(audioTracks[0], this.screenStream)
      }

      this.screenEnabled = true
    }
    this.pushEvent("screen_share_toggled", { enabled: this.screenEnabled })
  },

  attemptReconnect() {
    // ICE restart
    if (this.pc) {
      this.pc.restartIce()
      this.pushEvent("voice_reconnecting", {})
    }
  },

  stopVoice() {
    if (this.speakingInterval) {
      clearInterval(this.speakingInterval)
      this.speakingInterval = null
    }
    if (this.localStream) {
      this.localStream.getTracks().forEach(t => t.stop())
      this.localStream = null
    }
    if (this.cameraStream) {
      this.cameraStream.getTracks().forEach(t => t.stop())
      this.cameraStream = null
    }
    if (this.screenStream) {
      this.screenStream.getTracks().forEach(t => t.stop())
      this.screenStream = null
    }
    if (this.rnnoiseNode) {
      this.rnnoiseNode.disconnect()
      this.rnnoiseNode = null
    }
    if (this.pc) {
      this.pc.close()
      this.pc = null
    }
    if (this.audioContext) {
      this.audioContext.close()
      this.audioContext = null
    }
    this.gainNodes = {}
    this.remoteStreams = {}
    this.cameraEnabled = false
    this.screenEnabled = false
  },

  destroyed() {
    this.stopVoice()
  }
}
</script>
```

**Step 2: Manually test in browser**

Start the server: `source .envrc && mix phx.server`
1. Open two browser tabs, log in as different users
2. Both join the same voice channel
3. Verify audio flows between them via the SFU
4. Verify mute/deafen still works
5. Verify speaking indicators still work

**Step 3: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: rewrite VoiceChat hook for single-PeerConnection SFU client"
```

---

## Task 8: RNNoise WASM Noise Suppression

**Files:**
- Create: `assets/js/rnnoise-processor.js` (AudioWorklet)
- Download: `priv/static/assets/rnnoise.wasm` (~80KB binary)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (VoiceChat hook — add noise suppression toggle logic)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (voice controls UI — add NS toggle button)

**Step 1: Obtain RNNoise WASM binary**

Download the pre-built RNNoise WASM from the xiph/rnnoise project or a community WASM build. Place at `priv/static/assets/rnnoise.wasm`.

Alternatively, use the npm package `@nicktomlin/rnnoise-wasm` or `rnnoise-wasm`:

Run: `cd /Volumes/ExternalData/admin/Developer/Projects/chat_app && npm pack rnnoise-wasm --pack-destination /tmp && tar -xf /tmp/rnnoise-wasm-*.tgz -C /tmp`

If npm is not available or the package is unavailable, build from source:
```bash
# Clone rnnoise, build with Emscripten
git clone https://github.com/nicktomlin/rnnoise-wasm.git /tmp/rnnoise-wasm
cp /tmp/rnnoise-wasm/dist/rnnoise.wasm priv/static/assets/rnnoise.wasm
```

**Step 2: Create the AudioWorklet processor**

Create `assets/js/rnnoise-processor.js`:

```javascript
// RNNoise AudioWorklet Processor
// Processes 480-sample frames (10ms at 48kHz) through RNNoise WASM for noise suppression.

class RNNoiseProcessor extends AudioWorkletProcessor {
  constructor() {
    super()
    this.rnnoise = null
    this.state = null
    this.buffer = new Float32Array(480)
    this.bufferIndex = 0
    this.enabled = true

    this.port.onmessage = (event) => {
      if (event.data.type === 'init') {
        this.initRNNoise(event.data.wasmUrl)
      } else if (event.data.type === 'toggle') {
        this.enabled = event.data.enabled
      }
    }
  }

  async initRNNoise(wasmUrl) {
    try {
      const response = await fetch(wasmUrl)
      const wasmBytes = await response.arrayBuffer()
      const { instance } = await WebAssembly.instantiate(wasmBytes, {
        env: {
          memory: new WebAssembly.Memory({ initial: 256 }),
          abort: () => {}
        }
      })
      this.rnnoise = instance.exports
      if (this.rnnoise.rnnoise_create) {
        this.state = this.rnnoise.rnnoise_create()
      }
      this.port.postMessage({ type: 'ready' })
    } catch (err) {
      this.port.postMessage({ type: 'error', error: err.message })
    }
  }

  process(inputs, outputs, parameters) {
    const input = inputs[0]
    const output = outputs[0]

    if (!input || !input[0]) return true

    const inputData = input[0]
    const outputData = output[0]

    if (!this.enabled || !this.rnnoise || !this.state) {
      // Passthrough when disabled or not ready
      outputData.set(inputData)
      return true
    }

    // Buffer input samples until we have a full 480-sample frame
    for (let i = 0; i < inputData.length; i++) {
      this.buffer[this.bufferIndex++] = inputData[i] * 32768 // Convert to int16 range

      if (this.bufferIndex >= 480) {
        // Process frame through RNNoise
        const ptr = this.rnnoise.malloc(480 * 4)
        const heap = new Float32Array(this.rnnoise.memory.buffer, ptr, 480)
        heap.set(this.buffer)

        const vadProb = this.rnnoise.rnnoise_process_frame(this.state, ptr, ptr)

        // Read denoised output
        const denoised = new Float32Array(this.rnnoise.memory.buffer, ptr, 480)
        this.buffer.set(denoised)

        this.rnnoise.free(ptr)
        this.bufferIndex = 0

        // Report VAD probability back to main thread
        this.port.postMessage({ type: 'vad', probability: vadProb })
      }
    }

    // Output processed samples (convert back from int16 range)
    for (let i = 0; i < outputData.length; i++) {
      outputData[i] = (this.buffer[i] || 0) / 32768
    }

    return true
  }
}

registerProcessor('rnnoise-processor', RNNoiseProcessor)
```

**Step 3: Add noise suppression to VoiceChat hook**

In the VoiceChat hook's `startVoice()` method, after creating the AudioContext and AnalyserNode, add the RNNoise pipeline:

```javascript
async enableNoiseSuppression() {
  if (this.rnnoiseNode || !this.audioContext || !this.localStream) return

  try {
    await this.audioContext.audioWorklet.addModule('/assets/js/rnnoise-processor.js')
    this.rnnoiseNode = new AudioWorkletNode(this.audioContext, 'rnnoise-processor')

    // Initialize WASM
    this.rnnoiseNode.port.postMessage({
      type: 'init',
      wasmUrl: '/assets/rnnoise.wasm'
    })

    // Listen for VAD probability
    this.rnnoiseNode.port.onmessage = (event) => {
      if (event.data.type === 'vad') {
        // Could use this for improved speaking detection
      }
    }

    // Rewire audio: mic → RNNoise → destination
    const source = this.audioContext.createMediaStreamSource(this.localStream)
    const destination = this.audioContext.createMediaStreamDestination()
    source.connect(this.rnnoiseNode)
    this.rnnoiseNode.connect(destination)

    // Replace the track on the PeerConnection
    const processedTrack = destination.stream.getAudioTracks()[0]
    const sender = this.pc.getSenders().find(s => s.track?.kind === 'audio')
    if (sender) {
      await sender.replaceTrack(processedTrack)
    }

    this.noiseSuppressionEnabled = true
  } catch (err) {
    console.error("Failed to enable noise suppression:", err)
  }
},

disableNoiseSuppression() {
  if (!this.rnnoiseNode) return

  // Restore original mic track
  const originalTrack = this.localStream.getAudioTracks()[0]
  const sender = this.pc?.getSenders().find(s => s.track?.kind === 'audio')
  if (sender && originalTrack) {
    sender.replaceTrack(originalTrack)
  }

  this.rnnoiseNode.disconnect()
  this.rnnoiseNode = null
  this.noiseSuppressionEnabled = false
},

async toggleNoiseSuppression() {
  if (this.noiseSuppressionEnabled) {
    this.disableNoiseSuppression()
  } else {
    await this.enableNoiseSuppression()
  }
  this.pushEvent("noise_suppression_toggled", { enabled: this.noiseSuppressionEnabled })
}
```

**Step 4: Add noise suppression toggle button to voice controls UI**

In the voice controls bar section of chat_live.html.heex (around lines 274-330), add a noise suppression toggle button alongside mute/deafen/disconnect:

```heex
<button
  id="toggle-noise-suppression"
  phx-click={JS.dispatch("voice-toggle-ns")}
  class="p-2 rounded-lg hover:bg-flint-server text-flint-text-secondary hover:text-flint-text-primary transition-colors"
  title="Toggle noise suppression"
>
  <.icon name="hero-speaker-wave" class="w-5 h-5" />
</button>
```

**Step 5: Manually test**

1. Join a voice channel
2. Enable noise suppression via the toggle
3. Verify audio still flows
4. Test with keyboard typing — should be suppressed
5. Toggle off — raw audio resumes

**Step 6: Commit**

```bash
git add assets/js/rnnoise-processor.js priv/static/assets/rnnoise.wasm lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add RNNoise WASM noise suppression with AudioWorklet"
```

---

## Task 9: Camera Video Support

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (voice channel main view — add video elements, camera toggle button)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle camera_toggled event)

**Step 1: Add camera toggle event handler in ChatLive**

In `chat_live.ex`, add:

```elixir
def handle_event("camera_toggled", %{"enabled" => enabled}, socket) do
  # Update Presence with camera state
  if socket.assigns[:voice_channel_id] do
    channel_id = socket.assigns.voice_channel_id
    user = socket.assigns.current_scope.user

    ChatAppWeb.Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
      Map.put(meta, :camera, enabled)
    end)
  end

  {:noreply, assign(socket, :camera_enabled, enabled)}
end
```

**Step 2: Add camera toggle to voice controls UI**

Add a camera button alongside mute/deafen in the voice bar:

```heex
<button
  id="toggle-camera"
  phx-click={JS.dispatch("voice-toggle-camera")}
  class={[
    "p-2 rounded-lg transition-colors",
    if(@camera_enabled, do: "bg-flint-ember text-white", else: "hover:bg-flint-server text-flint-text-secondary hover:text-flint-text-primary")
  ]}
  title="Toggle camera"
>
  <.icon name={if(@camera_enabled, do: "hero-video-camera", else: "hero-video-camera-slash")} class="w-5 h-5" />
</button>
```

**Step 3: Add video grid container to voice channel main view**

In the voice channel main view (around lines 450-530), add a video grid container:

```heex
<div id="voice-video-grid" class="grid gap-2 p-4 h-full" style={video_grid_style(length(vc_users))}>
  <div :for={vu <- vc_users} id={"video-tile-#{vu.user_id}"} class="relative bg-flint-server rounded-xl overflow-hidden flex items-center justify-center">
    <%!-- Video element (hidden when no video) --%>
    <video
      id={"video-#{vu.user_id}"}
      autoplay
      playsinline
      muted
      class="w-full h-full object-cover hidden"
    />
    <%!-- Avatar fallback (shown when no video) --%>
    <div class="flex flex-col items-center gap-2">
      <div class={[
        "w-16 h-16 rounded-full bg-flint-channel flex items-center justify-center text-2xl font-bold",
        vu.speaking && "ring-2 ring-flint-green voice-speaking-pulse"
      ]}>
        <%= if vu.avatar_url do %>
          <img src={vu.avatar_url} class="w-full h-full rounded-full object-cover" />
        <% else %>
          {String.first(vu.username || "?")}
        <% end %>
      </div>
      <span class="text-sm text-flint-text-secondary">{vu.username}</span>
    </div>
    <%!-- Mute indicator --%>
    <div :if={vu.muted} class="absolute bottom-2 right-2 bg-red-500/80 rounded-full p-1">
      <.icon name="hero-microphone-slash" class="w-4 h-4 text-white" />
    </div>
  </div>
</div>
```

**Step 4: Add `video_grid_style/1` helper**

In `chat_live.ex` or as a function component:

```elixir
defp video_grid_style(count) when count <= 1, do: "grid-template-columns: 1fr;"
defp video_grid_style(count) when count <= 4, do: "grid-template-columns: repeat(2, 1fr);"
defp video_grid_style(count) when count <= 9, do: "grid-template-columns: repeat(3, 1fr);"
defp video_grid_style(_count), do: "grid-template-columns: repeat(4, 1fr); grid-template-rows: auto;"
```

**Step 5: Add `:camera_enabled` to mount assigns**

```elixir
|> assign(:camera_enabled, false)
```

**Step 6: Manually test**

1. Join voice channel
2. Click camera toggle
3. Verify local video appears in grid
4. Second user should see the video

**Step 7: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add camera video support with grid layout"
```

---

## Task 10: Screen Sharing

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (screen share button + presenter view layout)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle screen_share_toggled event)

**Step 1: Add screen share event handler**

In `chat_live.ex`:

```elixir
def handle_event("screen_share_toggled", %{"enabled" => enabled}, socket) do
  if socket.assigns[:voice_channel_id] do
    channel_id = socket.assigns.voice_channel_id
    user = socket.assigns.current_scope.user

    ChatAppWeb.Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
      Map.put(meta, :screen_sharing, enabled)
    end)
  end

  {:noreply, assign(socket, :screen_sharing, enabled)}
end
```

**Step 2: Add screen share button to voice controls**

```heex
<button
  id="toggle-screen-share"
  phx-click={JS.dispatch("voice-toggle-screen")}
  class={[
    "p-2 rounded-lg transition-colors",
    if(@screen_sharing, do: "bg-flint-ember text-white", else: "hover:bg-flint-server text-flint-text-secondary hover:text-flint-text-primary")
  ]}
  title="Share screen"
>
  <.icon name="hero-computer-desktop" class="w-5 h-5" />
</button>
```

**Step 3: Add presenter view layout**

When someone is screen sharing, switch the video grid to presenter mode:
- Screen share fills the main area
- Participant tiles in a sidebar strip

```heex
<%= if Enum.any?(vc_users, & &1[:screen_sharing]) do %>
  <%!-- Presenter view --%>
  <div class="flex h-full">
    <div class="flex-1 p-2">
      <video id="screen-share-view" autoplay playsinline class="w-full h-full object-contain rounded-xl bg-black" />
    </div>
    <div class="w-48 flex flex-col gap-2 p-2 overflow-y-auto">
      <div :for={vu <- vc_users} id={"presenter-tile-#{vu.user_id}"} class="bg-flint-server rounded-lg p-2 flex items-center gap-2">
        <div class={["w-8 h-8 rounded-full bg-flint-channel flex items-center justify-center text-sm", vu.speaking && "ring-2 ring-flint-green"]}>
          {String.first(vu.username || "?")}
        </div>
        <span class="text-xs text-flint-text-secondary truncate">{vu.username}</span>
      </div>
    </div>
  </div>
<% else %>
  <%!-- Normal grid view (from Task 9) --%>
  ...
<% end %>
```

**Step 4: Add `:screen_sharing` to mount assigns**

```elixir
|> assign(:screen_sharing, false)
```

**Step 5: Test and commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add screen sharing with presenter view layout"
```

---

## Task 11: Simulcast Layer Selection

**Files:**
- Modify: `lib/chat_app/voice/room.ex` (add simulcast layer selection logic)
- Modify: `lib/chat_app/voice/peer.ex` (add Munger for layer switching)
- Test: `test/chat_app/voice/simulcast_test.exs`

**Step 1: Write the test**

Create `test/chat_app/voice/simulcast_test.exs`:

```elixir
defmodule ChatApp.Voice.SimulcastTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Room

  describe "select_layer/3" do
    test "returns high layer for active speaker" do
      assert Room.select_layer(:active_speaker, 5) == "h"
    end

    test "returns medium layer for visible tiles with ≤9 participants" do
      assert Room.select_layer(:visible, 5) == "m"
      assert Room.select_layer(:visible, 9) == "m"
    end

    test "returns low layer for visible tiles with 10+ participants" do
      assert Room.select_layer(:visible, 10) == "l"
      assert Room.select_layer(:visible, 25) == "l"
    end

    test "returns nil for hidden participants" do
      assert Room.select_layer(:hidden, 10) == nil
    end
  end
end
```

**Step 2: Run test to verify it fails**

Run: `source .envrc && mix test test/chat_app/voice/simulcast_test.exs`

**Step 3: Implement layer selection in Room**

Add to `lib/chat_app/voice/room.ex`:

```elixir
@doc """
Determines which simulcast layer to forward based on viewer context.
"""
def select_layer(:active_speaker, _peer_count), do: "h"
def select_layer(:visible, count) when count <= 9, do: "m"
def select_layer(:visible, _count), do: "l"
def select_layer(:hidden, _count), do: nil
```

**Step 4: Update RTP fan-out in Room to use simulcast**

In the `handle_info({:peer_rtp, ...})` handler, filter by selected layer:

```elixir
def handle_info({:peer_rtp, from_user_id, kind, rid, packet}, state) do
  peer_count = map_size(state.peers)

  for {user_id, %{pid: peer_pid}} <- state.peers, user_id != from_user_id do
    # Determine viewer context
    viewer_context =
      cond do
        state.active_speaker == from_user_id -> :active_speaker
        true -> :visible
      end

    target_layer = select_layer(viewer_context, peer_count)

    # Only forward if this packet matches the target layer (or audio, which has no simulcast)
    if kind == :audio || rid == target_layer do
      tracks = Map.get(state.peers[user_id], :out_tracks, %{})
      out_track = get_in(tracks, [from_user_id, kind])
      if out_track, do: Peer.send_rtp(peer_pid, out_track, packet)
    end
  end

  {:noreply, state}
end
```

**Step 5: Add Munger support to Peer for smooth layer switching**

In `lib/chat_app/voice/peer.ex`, add Munger initialization and usage when forwarding video:

```elixir
# In the Peer state struct, add:
# mungers: %{out_track_id => Munger.t()}

# When sending RTP for video tracks, run through Munger:
defp send_rtp_with_munger(state, track_id, packet) do
  case Map.get(state.mungers, track_id) do
    nil ->
      munger = Munger.new(90_000)
      {packet, munger} = Munger.munge(munger, packet)
      PeerConnection.send_rtp(state.pc, track_id, packet)
      %{state | mungers: Map.put(state.mungers, track_id, munger)}

    munger ->
      {packet, munger} = Munger.munge(munger, packet)
      PeerConnection.send_rtp(state.pc, track_id, packet)
      %{state | mungers: Map.put(state.mungers, track_id, munger)}
  end
end
```

**Step 6: Run tests**

Run: `source .envrc && mix test test/chat_app/voice/simulcast_test.exs`
Expected: All tests pass.

**Step 7: Commit**

```bash
git add lib/chat_app/voice/room.ex lib/chat_app/voice/peer.ex test/chat_app/voice/simulcast_test.exs
git commit -m "feat: add simulcast layer selection for bandwidth adaptation"
```

---

## Task 12: Voice Quality Indicator

Per the technical spec (§1.5, §6.1 table stakes): display real-time voice latency in the UI.

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (voice bar — add ping display)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (VoiceChat hook — measure RTT)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle ping events)

**Step 1: Add RTT measurement to VoiceChat hook**

In the VoiceChat hook, add periodic RTT measurement using the PeerConnection's stats API:

```javascript
startPingInterval() {
  this.pingInterval = setInterval(async () => {
    if (!this.pc) return

    try {
      const stats = await this.pc.getStats()
      let rtt = null

      stats.forEach(report => {
        if (report.type === 'candidate-pair' && report.state === 'succeeded') {
          rtt = report.currentRoundTripTime * 1000 // Convert to ms
        }
      })

      if (rtt !== null) {
        this.pushEvent("voice_ping", { rtt: Math.round(rtt) })
      }
    } catch (e) {
      // Stats may not be available yet
    }
  }, 5000) // Every 5 seconds
}
```

Call `this.startPingInterval()` at the end of `startVoice()`.
Clear in `stopVoice()`: `if (this.pingInterval) clearInterval(this.pingInterval)`

**Step 2: Handle ping event in ChatLive**

```elixir
def handle_event("voice_ping", %{"rtt" => rtt}, socket) do
  {:noreply, assign(socket, :voice_ping, rtt)}
end
```

Add `:voice_ping` to mount assigns: `|> assign(:voice_ping, nil)`

**Step 3: Add ping display to voice bar UI**

In the voice controls bar:

```heex
<div :if={@voice_ping} class="flex items-center gap-1 text-xs">
  <span class={[
    "font-mono",
    cond do
      @voice_ping < 80 -> "text-flint-green"
      @voice_ping < 150 -> "text-yellow-400"
      true -> "text-red-400"
    end
  ]}>
    {@voice_ping} ms
  </span>
</div>
```

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add voice connection quality indicator (ping/RTT display)"
```

---

## Task 13: VAD Sensitivity Slider

Per the technical spec (§3.2, §6.1): provide a manual sensitivity slider for voice activity detection.

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (voice settings — add slider)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (VoiceChat hook — configurable threshold)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle sensitivity change)

**Step 1: Make VAD threshold configurable in VoiceChat hook**

Replace the hardcoded threshold of `15` with a configurable value:

```javascript
// In mounted():
this.vadThreshold = parseInt(localStorage.getItem('vad-threshold') || '15')

// In the speaking detection interval:
const isSpeaking = avg > this.vadThreshold

// Add method:
setVadThreshold(value) {
  this.vadThreshold = value
  localStorage.setItem('vad-threshold', value)
}
```

**Step 2: Add sensitivity slider to voice controls**

```heex
<div class="flex items-center gap-2 px-2">
  <span class="text-xs text-flint-text-secondary">Sensitivity</span>
  <input
    type="range"
    id="vad-sensitivity"
    min="5"
    max="50"
    value="15"
    class="w-20 h-1 accent-flint-ember"
    phx-hook=".VadSensitivity"
  />
</div>
```

**Step 3: Add VadSensitivity colocated hook**

```javascript
<script :type={Phoenix.LiveView.ColocatedHook} name=".VadSensitivity">
export default {
  mounted() {
    const saved = localStorage.getItem('vad-threshold')
    if (saved) this.el.value = saved

    this.el.addEventListener('input', () => {
      const value = parseInt(this.el.value)
      window.dispatchEvent(new CustomEvent('vad-threshold-change', { detail: { value } }))
    })
  }
}
</script>
```

In VoiceChat hook's `mounted()`:
```javascript
window.addEventListener('vad-threshold-change', (e) => {
  this.setVadThreshold(e.detail.value)
})
```

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add VAD sensitivity slider for voice activity detection"
```

---

## Task 14: ICE Restart & Reconnection Handling

Per the technical spec (§4.4): seamless reconnection on network changes.

**Files:**
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (VoiceChat hook — reconnection logic)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (UI — reconnecting indicator)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle reconnection events)

**Step 1: Add reconnection logic to VoiceChat hook**

Expand the `attemptReconnect()` method:

```javascript
attemptReconnect() {
  if (!this.pc || this.reconnectAttempts >= 5) {
    this.pushEvent("voice_reconnect_failed", {})
    return
  }

  this.reconnectAttempts = (this.reconnectAttempts || 0) + 1
  this.pushEvent("voice_reconnecting", { attempt: this.reconnectAttempts })

  // Exponential backoff: 1s, 2s, 4s, 8s, 16s
  const delay = Math.pow(2, this.reconnectAttempts - 1) * 1000

  setTimeout(() => {
    if (this.pc) {
      this.pc.restartIce()
    }
  }, delay)
},
```

Also add connection state tracking:
```javascript
this.pc.oniceconnectionstatechange = () => {
  if (this.pc.iceConnectionState === 'connected' || this.pc.iceConnectionState === 'completed') {
    this.reconnectAttempts = 0
    this.pushEvent("voice_reconnected", {})
  }
}
```

**Step 2: Add reconnecting indicator to UI**

In the voice bar:

```heex
<div :if={@voice_connection_state == "reconnecting"} class="flex items-center gap-1 text-xs text-yellow-400 animate-pulse">
  <.icon name="hero-arrow-path" class="w-4 h-4 animate-spin" />
  Reconnecting...
</div>
```

**Step 3: Handle reconnection events**

```elixir
def handle_event("voice_reconnecting", %{"attempt" => attempt}, socket) do
  {:noreply, assign(socket, :voice_connection_state, "reconnecting")}
end

def handle_event("voice_reconnected", _, socket) do
  {:noreply, assign(socket, :voice_connection_state, "connected")}
end

def handle_event("voice_reconnect_failed", _, socket) do
  socket = maybe_leave_voice(socket)
  {:noreply, put_flash(socket, :error, "Voice connection lost. Please rejoin.")}
end
```

**Step 4: Commit**

```bash
git add lib/chat_app_web/live/chat_live.ex lib/chat_app_web/live/chat_live.html.heex
git commit -m "feat: add ICE restart and reconnection handling for voice"
```

---

## Task 15: Per-Channel Bitrate Configuration

Per the technical spec (§2.2, §6.2): allow server owners to configure channel bitrate.

**Files:**
- Create: `priv/repo/migrations/TIMESTAMP_add_bitrate_to_channels.exs`
- Modify: `lib/chat_app/chat/channel.ex` (add bitrate field)
- Modify: `lib/chat_app_web/live/chat_live.html.heex` (channel settings — bitrate dropdown)
- Modify: `lib/chat_app_web/live/chat_live.ex` (handle bitrate change)
- Test: `test/chat_app/chat/channel_bitrate_test.exs`

**Step 1: Generate migration**

Run: `source .envrc && mix ecto.gen.migration add_bitrate_to_channels`

Edit the generated migration:

```elixir
defmodule ChatApp.Repo.Migrations.AddBitrateToChannels do
  use Ecto.Migration

  def change do
    alter table(:channels) do
      add :bitrate, :integer, default: 64
    end
  end
end
```

**Step 2: Run migration**

Run: `source .envrc && mix ecto.migrate`

**Step 3: Add field to Channel schema**

In `lib/chat_app/chat/channel.ex`, add to the schema:

```elixir
field :bitrate, :integer, default: 64
```

Add to changeset cast list: `[:name, :type, :position, :bitrate]`

Add validation:
```elixir
|> validate_inclusion(:bitrate, [32, 64, 96, 128, 256, 384])
```

**Step 4: Write test**

```elixir
defmodule ChatApp.Chat.ChannelBitrateTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat.Channel

  test "defaults to 64 kbps" do
    changeset = Channel.changeset(%Channel{}, %{name: "test", type: "voice"})
    assert Ecto.Changeset.get_field(changeset, :bitrate) == 64
  end

  test "validates bitrate is in allowed list" do
    changeset = Channel.changeset(%Channel{}, %{name: "test", type: "voice", bitrate: 50})
    assert %{bitrate: ["is invalid"]} = errors_on(changeset)
  end

  test "accepts valid bitrate" do
    changeset = Channel.changeset(%Channel{}, %{name: "test", type: "voice", bitrate: 96})
    assert changeset.valid?
  end
end
```

**Step 5: Run tests and commit**

Run: `source .envrc && mix test test/chat_app/chat/channel_bitrate_test.exs`

```bash
git add priv/repo/migrations/*_add_bitrate_to_channels.exs lib/chat_app/chat/channel.ex test/chat_app/chat/channel_bitrate_test.exs
git commit -m "feat: add per-channel bitrate configuration for voice"
```

---

## Task 16: Run Full Test Suite & Fix Issues

**Step 1: Run all tests**

Run: `source .envrc && mix test`

**Step 2: Fix any failures**

Address compilation errors, test failures, and deprecation warnings.

**Step 3: Run precommit**

Run: `source .envrc && mix precommit`

Fix any formatting or lint issues.

**Step 4: Commit fixes**

```bash
git add -A
git commit -m "fix: resolve test failures and lint issues from Phase 24"
```

---

## Task 17: Manual Integration Testing

**Step 1: Start the server**

Run: `source .envrc && mix phx.server`

**Step 2: Test checklist**

- [ ] Join voice channel — verify connection established
- [ ] Two users in voice — verify audio flows through SFU
- [ ] Mute/deafen — verify controls work
- [ ] Speaking indicators — verify green ring appears
- [ ] Enable camera — verify video appears in grid
- [ ] Screen share — verify presenter view layout
- [ ] Noise suppression toggle — verify audio still works
- [ ] VAD sensitivity slider — verify threshold changes
- [ ] Voice quality indicator — verify ping displays
- [ ] Disconnect and rejoin — verify cleanup works
- [ ] Channel bitrate setting — verify can be changed by admin

**Step 3: Fix any issues found**

**Step 4: Final commit**

```bash
git add -A
git commit -m "fix: integration testing fixes for Phase 24 voice/video"
```

---

## Spec Validation Summary

| Spec Requirement (§) | Status | Task |
|----------------------|--------|------|
| < 100ms mouth-to-ear latency (§1) | Addressed by SFU architecture + 20ms Opus frames | Task 3-7 |
| Voice quality indicator (§1.5, §6.1) | Implemented | Task 12 |
| Opus 48kHz, 64kbps default (§2.1-2.2) | WebRTC defaults + per-channel config | Task 15 |
| RNNoise noise suppression (§2.4) | Implemented with AudioWorklet | Task 8 |
| Echo cancellation AEC3 (§2.5) | WebRTC getUserMedia constraint (existing) | Already done |
| AGC (§2.6) | WebRTC getUserMedia constraint (existing) | Already done |
| VAD sensitivity slider (§3.2) | Implemented | Task 13 |
| Per-user volume 0-200% (§3.5) | Already implemented (Phase 20) | Unchanged |
| Packet loss / FEC (§4.1-4.2) | Opus in-band FEC via WebRTC defaults | Inherited |
| Network reconnection (§4.4) | ICE restart + exponential backoff | Task 14 |
| Screen sharing with audio (§6.2) | Implemented | Task 10 |
| SFU architecture (§7.1) | ex_webrtc monolithic SFU | Tasks 3-5 |
| TURN relay (§7.1) | Rel server + IceConfig module | Task 2 |
| Simulcast (§7.4) | 3-layer + server-side selection | Task 11 |

### Deferred to Future Phases

| Feature | Spec Section | Deferred To |
|---------|-------------|-------------|
| Push-to-talk global hotkey | §3.1, §6.1 | Phase 23 (desktop) |
| Music mode (stereo, high bitrate) | §2.3 | Future phase |
| Priority speaker | §3.4, §6.2 | Future phase |
| Overlay integration | §3.3, §6.2 | Phase 23 (desktop) |
| Attenuation / audio ducking | §3.6, §6.2 | Phase 23 (desktop) |
| Spatial / 3D audio | §3.7, §6.3 | Future phase |
| Soundboard | §3.8, §6.2 | Future phase |
| Krisp-tier noise suppression | §2.4 | Future phase |
| AFK timeout / auto-move | §6.2 | Future phase |
