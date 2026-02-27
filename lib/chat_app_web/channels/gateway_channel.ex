defmodule ChatAppWeb.GatewayChannel do
  use Phoenix.Channel

  alias ChatApp.Chat
  alias ChatApp.Developers.GatewayIntents

  @heartbeat_interval 30_000

  @impl true
  def join("gateway:events", %{"intents" => intents}, socket) when is_integer(intents) do
    user = socket.assigns.current_user
    servers = Chat.list_servers_for_user(user.id)

    # Subscribe to PubSub topics for all user's servers
    for server <- servers do
      Phoenix.PubSub.subscribe(ChatApp.PubSub, "server:#{server.id}")

      for channel <- Chat.list_channels(server.id) do
        Phoenix.PubSub.subscribe(ChatApp.PubSub, "channel:#{channel.id}")
      end

      if GatewayIntents.has?(intents, GatewayIntents.presence()) do
        Phoenix.PubSub.subscribe(ChatApp.PubSub, "presence:server:#{server.id}")
      end
    end

    # Subscribe to interaction topic for the connected user (if they are a bot)
    if user.bot do
      Phoenix.PubSub.subscribe(ChatApp.PubSub, "interaction:#{user.id}")
    end

    # Start heartbeat timer
    Process.send_after(self(), :heartbeat, @heartbeat_interval)

    socket =
      socket
      |> assign(:intents, intents)
      |> assign(:server_ids, Enum.map(servers, & &1.id))
      |> assign(:last_heartbeat_ack, System.monotonic_time(:millisecond))

    {:ok, %{heartbeat_interval: @heartbeat_interval}, socket}
  end

  def join("gateway:events", _params, socket) do
    # Default to all intents if none specified
    join("gateway:events", %{"intents" => GatewayIntents.all()}, socket)
  end

  @impl true
  def handle_in("heartbeat", _payload, socket) do
    socket = assign(socket, :last_heartbeat_ack, System.monotonic_time(:millisecond))
    push(socket, "heartbeat_ack", %{})
    {:noreply, socket}
  end

  def handle_in("VOICE_CONNECT", %{"channel_id" => channel_id}, socket) do
    user = socket.assigns.current_user

    case ChatApp.Voice.RoomSupervisor.get_or_start_room(channel_id) do
      {:ok, room_pid} ->
        case ChatApp.Voice.Room.join(room_pid, user.id, self()) do
          :ok ->
            socket =
              socket
              |> assign(:voice_channel_id, channel_id)
              |> assign(:voice_room_pid, room_pid)

            ice_servers = ChatApp.Voice.IceConfig.client_ice_servers()

            {:reply, {:ok, %{channel_id: channel_id, ice_servers: ice_servers}}, socket}

          {:error, :room_full} ->
            {:reply, {:error, %{reason: "room_full"}}, socket}
        end

      {:error, reason} ->
        {:reply, {:error, %{reason: inspect(reason)}}, socket}
    end
  end

  def handle_in("VOICE_DISCONNECT", _payload, socket) do
    socket = maybe_leave_voice(socket)
    {:reply, :ok, socket}
  end

  def handle_in("VOICE_SDP_ANSWER", %{"sdp" => sdp}, socket) do
    if socket.assigns[:voice_room_pid] do
      ChatApp.Voice.Room.answer(
        socket.assigns.voice_room_pid,
        socket.assigns.current_user.id,
        sdp
      )
    end

    {:noreply, socket}
  end

  def handle_in("VOICE_ICE_CANDIDATE", %{"candidate" => candidate}, socket) do
    if socket.assigns[:voice_room_pid] do
      ChatApp.Voice.Room.ice_candidate(
        socket.assigns.voice_room_pid,
        socket.assigns.current_user.id,
        candidate
      )
    end

    {:noreply, socket}
  end

  def handle_in("SET_ACTIVITY", %{"activity" => activity}, socket) do
    user = socket.assigns.current_user

    # Broadcast activity update to all user's server presence topics
    for server_id <- socket.assigns.server_ids do
      Phoenix.PubSub.broadcast(
        ChatApp.PubSub,
        "presence:server:#{server_id}",
        {:activity_update, user.id, activity}
      )
    end

    {:reply, :ok, socket}
  end

  def handle_in(_event, _payload, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_info(:heartbeat, socket) do
    now = System.monotonic_time(:millisecond)
    last = socket.assigns.last_heartbeat_ack

    if now - last > @heartbeat_interval * 2 do
      # Client missed heartbeat, disconnect
      {:stop, :normal, socket}
    else
      Process.send_after(self(), :heartbeat, @heartbeat_interval)
      {:noreply, socket}
    end
  end

  # Forward PubSub messages as gateway events
  def handle_info({:new_message, message}, socket) do
    maybe_push(socket, "MESSAGE_CREATE", %{
      id: message.id,
      channel_id: message.channel_id,
      content: message.content,
      author_id: message.user_id,
      timestamp: message.inserted_at
    })

    {:noreply, socket}
  end

  def handle_info({:message_updated, message}, socket) do
    maybe_push(socket, "MESSAGE_UPDATE", %{
      id: message.id,
      channel_id: message.channel_id,
      content: message.content,
      edited_at: message.edited_at
    })

    {:noreply, socket}
  end

  def handle_info({:message_deleted, message_id, channel_id}, socket) do
    maybe_push(socket, "MESSAGE_DELETE", %{
      id: message_id,
      channel_id: channel_id
    })

    {:noreply, socket}
  end

  def handle_info({:member_joined, membership}, socket) do
    maybe_push(socket, "MEMBER_JOIN", %{
      server_id: membership.server_id,
      user_id: membership.user_id
    })

    {:noreply, socket}
  end

  def handle_info({:member_left, server_id, user_id}, socket) do
    maybe_push(socket, "MEMBER_LEAVE", %{
      server_id: server_id,
      user_id: user_id
    })

    {:noreply, socket}
  end

  def handle_info({:typing, channel_id, user_id}, socket) do
    maybe_push(socket, "TYPING_START", %{
      channel_id: channel_id,
      user_id: user_id
    })

    {:noreply, socket}
  end

  def handle_info({:presence_diff, _diff} = msg, socket) do
    maybe_push(socket, "PRESENCE_UPDATE", %{diff: inspect(msg)})
    {:noreply, socket}
  end

  # Voice SFU events forwarded to the bot client
  def handle_info({:voice_offer, %{user_id: _user_id, sdp: sdp}}, socket) do
    push(socket, "VOICE_SDP_OFFER", %{sdp: sdp.sdp})
    {:noreply, socket}
  end

  def handle_info({:voice_ice_candidate, %{user_id: _user_id, candidate: candidate}}, socket) do
    push(socket, "VOICE_ICE_CANDIDATE", %{candidate: candidate})
    {:noreply, socket}
  end

  def handle_info({:voice_peer_joined, %{user_id: peer_id}}, socket) do
    push(socket, "VOICE_PEER_JOIN", %{user_id: peer_id})
    {:noreply, socket}
  end

  def handle_info({:voice_peer_left, %{user_id: peer_id}}, socket) do
    push(socket, "VOICE_PEER_LEAVE", %{user_id: peer_id})
    {:noreply, socket}
  end

  # Bot interactions (button clicks, select menus)
  def handle_info(%{type: "INTERACTION_CREATE"} = interaction, socket) do
    push(socket, "INTERACTION_CREATE", interaction)
    {:noreply, socket}
  end

  # Catch-all for unhandled PubSub messages
  def handle_info(_msg, socket) do
    {:noreply, socket}
  end

  @impl true
  def terminate(_reason, socket) do
    maybe_leave_voice(socket)
    :ok
  end

  defp maybe_leave_voice(socket) do
    if socket.assigns[:voice_room_pid] && Process.alive?(socket.assigns.voice_room_pid) do
      ChatApp.Voice.Room.leave(socket.assigns.voice_room_pid, socket.assigns.current_user.id)
    end

    socket
    |> assign(:voice_channel_id, nil)
    |> assign(:voice_room_pid, nil)
  end

  defp maybe_push(socket, event, payload) do
    intent = GatewayIntents.intent_for_event(event)

    if intent == 0 or GatewayIntents.has?(socket.assigns.intents, intent) do
      push(socket, event, payload)
    end
  end
end
