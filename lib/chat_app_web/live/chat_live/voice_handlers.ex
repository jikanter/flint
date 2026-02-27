defmodule ChatAppWeb.ChatLive.VoiceHandlers do
  @moduledoc """
  Voice-related event and info handlers extracted from ChatLive.
  Import this module in ChatLive to delegate voice callbacks.
  """

  import Phoenix.LiveView
  import Phoenix.Component, only: [assign: 3]

  alias ChatAppWeb.Presence

  ## Handle Events

  def handle_voice_event("join_voice", %{"channel-id" => channel_id_str}, socket) do
    channel_id = String.to_integer(channel_id_str)
    user = socket.assigns.current_scope.user

    # Leave current voice channel if any
    socket = maybe_leave_voice(socket)

    # Get or create the SFU room, then join
    {:ok, room_pid} = ChatApp.Voice.RoomSupervisor.get_or_start_room(channel_id)

    case ChatApp.Voice.Room.join(room_pid, user.id, self()) do
      :ok ->
        # Track presence on the voice channel topic
        Presence.track(self(), "voice:#{channel_id}", to_string(user.id), %{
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

        voice_users = rebuild_voice_users_for_channel(socket.assigns.voice_users, channel_id)

        {:noreply,
         socket
         |> assign(:voice_channel_id, channel_id)
         |> assign(:voice_room_pid, room_pid)
         |> assign(:voice_state, %{muted: false, deafened: false, speaking: false})
         |> assign(:voice_connection_state, :connecting)
         |> assign(:voice_users, voice_users)
         |> push_event("voice_joined", %{ice_servers: ice_servers})}

      {:error, :room_full} ->
        {:noreply, put_flash(socket, :error, "Voice channel is full (max 25 users)")}
    end
  end

  def handle_voice_event("leave_voice", _, socket) do
    socket =
      socket
      |> maybe_leave_voice()
      |> push_event("voice_stop", %{})

    {:noreply, socket}
  end

  def handle_voice_event("toggle_mute", _, socket) do
    voice_state = socket.assigns.voice_state
    new_muted = !voice_state.muted

    voice_state = %{voice_state | muted: new_muted}
    socket = update_voice_presence(socket, voice_state)

    {:noreply,
     socket
     |> assign(:voice_state, voice_state)
     |> push_event("voice_mute", %{muted: new_muted})}
  end

  def handle_voice_event("toggle_deafen", _, socket) do
    voice_state = socket.assigns.voice_state
    new_deafened = !voice_state.deafened
    # Deafen implies mute
    new_muted = if new_deafened, do: true, else: voice_state.muted

    voice_state = %{voice_state | deafened: new_deafened, muted: new_muted}
    socket = update_voice_presence(socket, voice_state)

    {:noreply,
     socket
     |> assign(:voice_state, voice_state)
     |> push_event("voice_deafen", %{deafened: new_deafened, muted: new_muted})}
  end

  def handle_voice_event("voice_speaking", %{"speaking" => speaking}, socket) do
    voice_state = %{socket.assigns.voice_state | speaking: speaking}
    socket = update_voice_presence(socket, voice_state)
    {:noreply, assign(socket, :voice_state, voice_state)}
  end

  def handle_voice_event("voice_connection_state", %{"state" => state}, socket) do
    {:noreply, assign(socket, :voice_connection_state, String.to_atom(state))}
  end

  def handle_voice_event("sdp_answer", %{"sdp" => sdp_json}, socket) do
    if socket.assigns[:voice_room_pid] do
      sdp = %ExWebRTC.SessionDescription{type: :answer, sdp: sdp_json}

      ChatApp.Voice.Room.answer(
        socket.assigns.voice_room_pid,
        socket.assigns.current_scope.user.id,
        sdp
      )
    end

    {:noreply, socket}
  end

  def handle_voice_event("ice_candidate", %{"candidate" => candidate_json}, socket) do
    if socket.assigns[:voice_room_pid] && candidate_json do
      candidate = %ExWebRTC.ICECandidate{
        candidate: candidate_json["candidate"],
        sdp_mid: candidate_json["sdpMid"],
        sdp_m_line_index: candidate_json["sdpMLineIndex"]
      }

      ChatApp.Voice.Room.ice_candidate(
        socket.assigns.voice_room_pid,
        socket.assigns.current_scope.user.id,
        candidate
      )
    end

    {:noreply, socket}
  end

  def handle_voice_event("camera_toggled", %{"enabled" => enabled}, socket) do
    if socket.assigns[:voice_channel_id] do
      channel_id = socket.assigns.voice_channel_id
      user = socket.assigns.current_scope.user

      Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
        Map.put(meta, :camera, enabled)
      end)
    end

    {:noreply, assign(socket, :camera_enabled, enabled)}
  end

  def handle_voice_event("screen_share_toggled", %{"enabled" => enabled}, socket) do
    if socket.assigns[:voice_channel_id] do
      channel_id = socket.assigns.voice_channel_id
      user = socket.assigns.current_scope.user

      Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
        Map.put(meta, :screen_sharing, enabled)
      end)
    end

    {:noreply, assign(socket, :screen_sharing, enabled)}
  end

  def handle_voice_event("noise_suppression_toggled", %{"enabled" => enabled}, socket) do
    {:noreply, assign(socket, :noise_suppression_enabled, enabled)}
  end

  def handle_voice_event("voice_ping", %{"rtt" => rtt}, socket) do
    {:noreply, assign(socket, :voice_ping, rtt)}
  end

  def handle_voice_event("voice_reconnecting", %{"attempt" => _attempt}, socket) do
    {:noreply, assign(socket, :voice_connection_state, "reconnecting")}
  end

  def handle_voice_event("voice_reconnected", _, socket) do
    {:noreply, assign(socket, :voice_connection_state, "connected")}
  end

  def handle_voice_event("voice_reconnect_failed", _, socket) do
    socket = maybe_leave_voice(socket)
    {:noreply, put_flash(socket, :error, "Voice connection lost. Please rejoin.")}
  end

  ## Handle Info

  def handle_voice_info({:voice_offer, %{user_id: _user_id, sdp: sdp}}, socket) do
    {:noreply, push_event(socket, "sdp_offer", %{sdp: sdp.sdp})}
  end

  def handle_voice_info(
        {:voice_ice_candidate, %{user_id: _user_id, candidate: candidate}},
        socket
      ) do
    {:noreply,
     push_event(socket, "ice_candidate", %{
       candidate: %{
         candidate: candidate.candidate,
         sdpMid: candidate.sdp_mid,
         sdpMLineIndex: candidate.sdp_m_line_index
       }
     })}
  end

  def handle_voice_info({:voice_peer_joined, %{user_id: _user_id}}, socket) do
    {:noreply, socket}
  end

  def handle_voice_info({:voice_peer_left, %{user_id: _user_id}}, socket) do
    {:noreply, socket}
  end

  def handle_voice_info(
        %Phoenix.Socket.Broadcast{topic: "voice:" <> _channel_id, event: "presence_diff"} =
          broadcast,
        socket
      ) do
    channel_id_str = String.replace_prefix(broadcast.topic, "voice:", "")
    channel_id = String.to_integer(channel_id_str)
    voice_users = rebuild_voice_users_for_channel(socket.assigns.voice_users, channel_id)

    # If we're in voice for this channel, push peer join/leave events
    socket =
      if socket.assigns.voice_channel_id == channel_id do
        current_user_id = socket.assigns.current_scope.user.id

        # Extract joins (excluding self)
        joins =
          broadcast.payload.joins
          |> Map.reject(fn {id, _} -> String.to_integer(id) == current_user_id end)
          |> Enum.map(fn {id, %{metas: [meta | _]}} ->
            %{user_id: String.to_integer(id), username: meta.username}
          end)

        # Extract leaves (excluding self)
        leaves =
          broadcast.payload.leaves
          |> Map.reject(fn {id, _} -> String.to_integer(id) == current_user_id end)
          |> Enum.map(fn {id, _} -> String.to_integer(id) end)

        socket =
          Enum.reduce(joins, socket, fn peer, acc ->
            push_event(acc, "voice_peer_joined", %{
              user_id: peer.user_id,
              username: peer.username
            })
          end)

        Enum.reduce(leaves, socket, fn peer_id, acc ->
          push_event(acc, "voice_peer_left", %{user_id: peer_id})
        end)
      else
        socket
      end

    {:noreply, assign(socket, :voice_users, voice_users)}
  end

  ## Voice Helpers

  def update_voice_presence(socket, voice_state) do
    case socket.assigns.voice_channel_id do
      nil ->
        socket

      channel_id ->
        user = socket.assigns.current_scope.user

        Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
          %{
            meta
            | muted: voice_state.muted,
              deafened: voice_state.deafened,
              speaking: voice_state.speaking
          }
        end)

        socket
    end
  end

  def maybe_leave_voice(socket) do
    case socket.assigns.voice_channel_id do
      nil ->
        socket

      channel_id ->
        user = socket.assigns.current_scope.user

        # Leave the SFU room
        if socket.assigns[:voice_room_pid] && Process.alive?(socket.assigns.voice_room_pid) do
          ChatApp.Voice.Room.leave(socket.assigns.voice_room_pid, user.id)
        end

        # Untrack presence
        Presence.untrack(self(), "voice:#{channel_id}", to_string(user.id))

        # Unsubscribe from voice topic
        ChatAppWeb.Endpoint.unsubscribe("voice:#{channel_id}")

        voice_users = rebuild_voice_users_for_channel(socket.assigns.voice_users, channel_id)

        socket
        |> assign(:voice_channel_id, nil)
        |> assign(:voice_room_pid, nil)
        |> assign(:voice_state, %{muted: false, deafened: false, speaking: false})
        |> assign(:voice_connection_state, nil)
        |> assign(:voice_ping, nil)
        |> assign(:camera_enabled, false)
        |> assign(:screen_sharing, false)
        |> assign(:voice_users, voice_users)
        |> push_event("voice_stop", %{})
    end
  end

  def build_voice_users(voice_channels) do
    Map.new(voice_channels, fn vc ->
      users =
        Presence.list("voice:#{vc.id}")
        |> Enum.map(fn {user_id, %{metas: [meta | _]}} ->
          Map.put(meta, :user_id, String.to_integer(user_id))
        end)

      {vc.id, users}
    end)
  end

  def rebuild_voice_users_for_channel(voice_users, channel_id) do
    users =
      Presence.list("voice:#{channel_id}")
      |> Enum.map(fn {user_id, %{metas: [meta | _]}} ->
        Map.put(meta, :user_id, String.to_integer(user_id))
      end)

    Map.put(voice_users, channel_id, users)
  end
end
