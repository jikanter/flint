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
  """

  use GenServer
  require Logger

  alias ChatApp.Voice.{Peer, IceConfig}
  alias ExWebRTC.RTP.Munger

  @default_max_peers 25

  defstruct [
    :channel_id,
    :max_peers,
    :peer_supervisor,
    # %{user_id => %{pid: peer_pid, liveview_pid: lv_pid, ref: monitor_ref}}
    peers: %{},
    # Active speaker user_id (most recently speaking)
    active_speaker: nil,
    # Mungers for simulcast layer switching: %{{from_uid, to_uid, kind} => {Munger.t(), current_layer}}
    mungers: %{},
    # Stage mode state (managed by Voice.Stage)
    stage: ChatApp.Voice.Stage.initial_state()
  ]

  ## Public API

  def start_link(opts) do
    name =
      case Map.get(opts, :registry_key) do
        nil -> nil
        key -> {:via, Registry, {ChatApp.Voice.RoomRegistry, key}}
      end

    GenServer.start_link(__MODULE__, opts, name: name)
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

  @doc """
  Determines which simulcast layer to forward based on viewer context.
  """
  def select_layer(:active_speaker, _peer_count), do: "h"
  def select_layer(:visible, count) when count <= 9, do: "m"
  def select_layer(:visible, _count), do: "l"
  def select_layer(:hidden, _count), do: nil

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
        DynamicSupervisor.start_child(
          state.peer_supervisor,
          {Peer, %{user_id: user_id, room_pid: self(), ice_servers: ice_servers}}
        )

      ref = Process.monitor(peer_pid)

      # Notify existing peers to add outbound transceivers for the new peer
      for {existing_user_id, %{pid: existing_pid, liveview_pid: existing_lv}} <- state.peers do
        Peer.add_outbound_peer(existing_pid, user_id)
        Peer.add_outbound_peer(peer_pid, existing_user_id)
        send(existing_lv, {:voice_peer_joined, %{user_id: user_id}})
      end

      peers =
        Map.put(state.peers, user_id, %{pid: peer_pid, liveview_pid: liveview_pid, ref: ref})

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
    peer_count = map_size(state.peers)

    state =
      Enum.reduce(state.peers, state, fn {user_id, %{pid: peer_pid}}, acc ->
        if user_id == from_user_id do
          acc
        else
          # Determine viewer context for simulcast
          viewer_context =
            cond do
              acc.active_speaker == from_user_id -> :active_speaker
              true -> :visible
            end

          target_layer = select_layer(viewer_context, peer_count)

          # Only forward if this packet matches the target layer (or audio, which has no simulcast)
          if kind == :audio || rid == nil || rid == target_layer do
            # Munge video packets for smooth simulcast transitions
            {munged_packet, acc} = munge_rtp(acc, from_user_id, user_id, kind, rid, packet)

            # Look up the outbound track for this sender's stream kind on the viewer's peer
            case get_in(acc.peers, [user_id, :out_tracks, from_user_id, kind]) do
              nil ->
                Peer.send_rtp(peer_pid, nil, munged_packet)

              track_id ->
                Peer.send_rtp(peer_pid, track_id, munged_packet)
            end

            acc
          else
            acc
          end
        end
      end)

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

  # Munge RTP packet for smooth simulcast layer transitions.
  # Audio packets pass through unchanged. Video packets are munged
  # to maintain continuous sequence numbers and timestamps across layer switches.
  defp munge_rtp(state, _from_uid, _to_uid, :audio, _rid, packet), do: {packet, state}

  defp munge_rtp(state, from_uid, to_uid, kind, rid, packet) do
    key = {from_uid, to_uid, kind}

    case Map.get(state.mungers, key) do
      nil ->
        # First packet on this path — create a new Munger for VP8 video at 90kHz
        munger = Munger.new(:vp8, 90_000)
        {munged_packet, munger} = Munger.munge(munger, packet)
        mungers = Map.put(state.mungers, key, {munger, rid})
        {munged_packet, %{state | mungers: mungers}}

      {munger, current_layer} ->
        # If the layer changed, signal the munger for offset recalculation
        munger =
          if rid != current_layer and rid != nil do
            Munger.update(munger)
          else
            munger
          end

        {munged_packet, munger} = Munger.munge(munger, packet)
        mungers = Map.put(state.mungers, key, {munger, rid || current_layer})
        {munged_packet, %{state | mungers: mungers}}
    end
  end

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

        # Clean up any mungers involving this peer
        mungers =
          state.mungers
          |> Enum.reject(fn {{from, to, _kind}, _} -> from == user_id or to == user_id end)
          |> Map.new()

        if map_size(remaining_peers) == 0 do
          Logger.debug("Room #{state.channel_id} is empty, stopping")
        end

        %{state | peers: remaining_peers, mungers: mungers}

      nil ->
        state
    end
  end
end
