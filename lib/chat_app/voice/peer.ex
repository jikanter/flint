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
  """

  use GenServer
  require Logger

  alias ExWebRTC.PeerConnection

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
        ice_port_range: ice_port_range()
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
    if track_id do
      PeerConnection.send_rtp(state.pc, track_id, packet)
    end

    {:noreply, state}
  end

  def handle_cast({:add_outbound_peer, peer_user_id}, state) do
    if state.negotiating do
      {:noreply,
       %{state | pending_ops: state.pending_ops ++ [{:add_outbound_peer, peer_user_id}]}}
    else
      state = do_add_outbound_peer(state, peer_user_id)
      {:noreply, state}
    end
  end

  def handle_cast({:remove_outbound_peer, peer_user_id}, state) do
    if state.negotiating do
      {:noreply,
       %{state | pending_ops: state.pending_ops ++ [{:remove_outbound_peer, peer_user_id}]}}
    else
      state = do_remove_outbound_peer(state, peer_user_id)
      {:noreply, state}
    end
  end

  def handle_cast(:renegotiate, state) do
    if state.negotiating do
      {:noreply, %{state | pending_ops: state.pending_ops ++ [:renegotiate]}}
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

  def handle_info(
        {:ex_webrtc, pc, {:connection_state_change, :failed}},
        %{pc: pc} = state
      ) do
    Logger.warning("Peer #{state.user_id} connection failed")
    send(state.room_pid, {:peer_down, state.user_id})
    {:stop, :normal, state}
  end

  def handle_info({:ex_webrtc, _pc, _msg}, state) do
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
      PeerConnection.stop(state.pc)
    end

    :ok
  end

  ## Private Helpers

  defp do_add_outbound_peer(state, peer_user_id) do
    # Add sendonly transceivers for this peer's streams (audio + 2 video)
    {:ok, audio_tr} = PeerConnection.add_transceiver(state.pc, :audio, direction: :sendonly)
    {:ok, video_cam_tr} = PeerConnection.add_transceiver(state.pc, :video, direction: :sendonly)

    {:ok, video_screen_tr} =
      PeerConnection.add_transceiver(state.pc, :video, direction: :sendonly)

    tracks = %{
      audio: audio_tr.sender.track && audio_tr.sender.track.id,
      video_camera: video_cam_tr.sender.track && video_cam_tr.sender.track.id,
      video_screen: video_screen_tr.sender.track && video_screen_tr.sender.track.id
    }

    out_tracks = Map.put(state.out_tracks, peer_user_id, tracks)

    # Trigger renegotiation
    send(self(), :create_offer)

    %{state | out_tracks: out_tracks}
  end

  defp do_remove_outbound_peer(state, peer_user_id) do
    out_tracks = Map.delete(state.out_tracks, peer_user_id)
    send(self(), :create_offer)
    %{state | out_tracks: out_tracks}
  end

  defp classify_track(track, state) do
    existing_kinds = Map.values(state.in_tracks)

    case track.kind do
      :audio ->
        :audio

      :video ->
        if :video_camera in existing_kinds, do: :video_screen, else: :video_camera
    end
  end

  defp ice_port_range do
    min = System.get_env("ICE_PORT_MIN", "50000") |> String.to_integer()
    max = System.get_env("ICE_PORT_MAX", "60000") |> String.to_integer()
    min..max
  end

  defp process_pending_ops(%{pending_ops: []} = state), do: state

  defp process_pending_ops(%{pending_ops: [op | rest]} = state) do
    state = %{state | pending_ops: rest}

    state =
      case op do
        {:add_outbound_peer, peer_user_id} -> do_add_outbound_peer(state, peer_user_id)
        {:remove_outbound_peer, peer_user_id} -> do_remove_outbound_peer(state, peer_user_id)
        :renegotiate -> state
      end

    process_pending_ops(state)
  end
end
