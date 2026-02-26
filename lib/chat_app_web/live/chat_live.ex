defmodule ChatAppWeb.ChatLive do
  use ChatAppWeb, :live_view

  alias ChatApp.{Accounts, Chat, ContentScanner, Moderation, RateLimiter}
  alias ChatApp.Chat.{Server, Channel, Message, Permissions}
  alias ChatAppWeb.Presence

  @welcome_messages [
    "Strike up something new.",
    "Pull up a seat by the fire.",
    "Ready to spark a conversation?",
    "The fire's lit. Come say hey.",
    "Good kindling starts here.",
    "Stories start with a spark.",
    "Warm hands, warm company.",
    "Another log on the fire.",
    "What are we building tonight?",
    "The embers are glowing."
  ]

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    servers = Chat.list_servers_for_user(user.id)

    socket =
      socket
      |> assign(:servers, servers)
      |> assign(:server, nil)
      |> assign(:channels, [])
      |> assign(:channel, nil)
      |> assign(:members, [])
      |> assign(:membership, nil)
      |> assign(:roles, [])
      |> assign(:bans, [])
      |> assign(:online_user_ids, MapSet.new())
      |> assign(:user_statuses, %{})
      |> assign(:server_form, to_form(Server.changeset(%Server{}, %{})))
      |> assign(:channel_form, to_form(Channel.changeset(%Channel{}, %{})))
      |> assign(:message_form, to_form(Message.changeset(%Message{}, %{})))
      |> assign(:editing_message_id, nil)
      |> assign(:edit_form, nil)
      |> assign(:editing_channel_id, nil)
      |> assign(:edit_channel_form, nil)
      |> assign(:settings_server_form, nil)
      |> assign(:popover_user, nil)
      |> assign(:emoji_picker_message_id, nil)
      |> assign(:search_open, false)
      |> assign(:search_query, "")
      |> assign(:search_results, [])
      |> assign(:search_channel_id, nil)
      |> assign(:search_user_id, nil)
      |> assign(:search_from_date, nil)
      |> assign(:search_to_date, nil)
      |> assign(:unread_counts, %{})
      |> assign(:mention_counts, %{})
      |> assign(:replying_to, nil)
      |> assign(:reply_counts, %{})
      |> assign(:thread_parent, nil)
      |> assign(:thread_messages, [])
      |> assign(:typing_users, %{})
      |> assign(:mobile_sidebar_open, false)
      |> assign(:mobile_members_open, false)
      |> assign(:pins_open, false)
      |> assign(:pinned_messages, [])
      |> assign(:voice_channel_id, nil)
      |> assign(:voice_room_pid, nil)
      |> assign(:voice_state, %{muted: false, deafened: false, speaking: false})
      |> assign(:voice_users, %{})
      |> assign(:voice_connection_state, nil)
      |> assign(:server_online_counts, server_online_counts(servers))
      |> assign(:oldest_message_id, nil)
      |> assign(:has_more_messages, false)
      |> assign(:custom_emojis, [])
      |> assign(:emoji_name, "")
      |> assign(:edit_history_message_id, nil)
      |> assign(:edit_history_versions, [])
      |> assign(:welcome_message, Enum.random(@welcome_messages))
      |> assign(:channel_loading, false)
      |> assign(:confirm_title, "Are you sure?")
      |> assign(:confirm_message, "")
      |> assign(:confirm_event, nil)
      |> assign(:confirm_params, %{})
      |> assign(:confirm_danger, false)
      |> assign(:settings_tab, "general")
      |> assign(:audit_logs, [])
      |> assign(:automod_rules, [])
      |> assign(:reports, [])
      |> assign(:blocked_ids, Accounts.blocked_user_ids(user.id))
      |> assign(:nsfw_confirmed, MapSet.new())
      |> assign(:nsfw_pending_channel, nil)
      |> assign(:raid_alert, false)
      |> stream(:messages, [])
      |> allow_upload(:attachment,
        accept: ~w(.jpg .jpeg .png .gif .webp .pdf .txt .zip .tar .gz),
        max_entries: 1,
        max_file_size: 8_000_000
      )
      |> allow_upload(:custom_emoji,
        accept: ~w(.png .jpg .jpeg .gif .webp),
        max_entries: 1,
        max_file_size: 256_000
      )

    # Track global presence (for DM online status cross-view)
    if connected?(socket) do
      Presence.track(self(), "presence:dm", to_string(user.id), %{
        username: user.username || user.email
      })
    end

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    user = socket.assigns.current_scope.user
    old_channel = socket.assigns.channel
    old_server = socket.assigns.server

    # Unsubscribe from old channel
    if old_channel do
      Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "channel:#{old_channel.id}")
    end

    # Unsubscribe from old server presence and admin topic
    if old_server do
      Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "presence:server:#{old_server.id}")
      Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "server:#{old_server.id}:admin")

      # Unsubscribe from old server's voice topics
      for vc <- socket.assigns.channels, vc.type == "voice" do
        Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "voice:#{vc.id}")
      end
    end

    # Auto-leave voice when switching servers
    new_server_id =
      case params do
        %{"server_id" => sid} -> sid
        _ -> nil
      end

    socket =
      if old_server && (new_server_id == nil || to_string(old_server.id) != new_server_id) do
        maybe_leave_voice(socket)
      else
        socket
      end

    socket =
      case params do
        %{"server_id" => server_id, "channel_id" => channel_id} ->
          send(self(), {:load_channel_data, server_id, channel_id})

          socket
          |> assign(:channel_loading, true)
          |> stream(:messages, [], reset: true)

        %{"server_id" => server_id} ->
          load_server_auto_channel(socket, user, server_id)

        _ ->
          socket
          |> assign(:server, nil)
          |> assign(:channels, [])
          |> assign(:channel, nil)
          |> assign(:members, [])
          |> assign(:membership, nil)
          |> assign(:roles, [])
          |> assign(:bans, [])
          |> assign(:online_user_ids, MapSet.new())
          |> assign(:user_statuses, %{})
          |> assign(:settings_server_form, nil)
          |> assign(:emoji_picker_message_id, nil)
          |> assign(:typing_users, %{})
          |> stream(:messages, [], reset: true)
      end

    # Auto-close mobile drawers on navigation
    socket = socket |> assign(:mobile_sidebar_open, false) |> assign(:mobile_members_open, false)

    {:noreply, socket}
  end

  defp load_server_and_channel(socket, user, server_id, channel_id) do
    server = Chat.get_server!(server_id)
    membership = Chat.get_membership(user.id, server.id)

    if membership do
      channels = Chat.list_channels(server.id)
      channel = Chat.get_channel!(channel_id)
      members = Chat.list_members(server.id)
      roles = Chat.list_roles(server.id)
      custom_emojis = Chat.list_custom_emojis(server.id)

      # NSFW gating: if channel is NSFW and not confirmed, show confirmation
      if channel.nsfw && !MapSet.member?(socket.assigns.nsfw_confirmed, channel.id) do
        socket
        |> assign(:server, server)
        |> assign(:channels, channels)
        |> assign(:channel, nil)
        |> assign(:members, Chat.list_members(server.id))
        |> assign(:membership, membership)
        |> assign(:roles, Chat.list_roles(server.id))
        |> assign(:nsfw_pending_channel, channel)
        |> assign(:settings_server_form, to_form(Server.changeset(server, %{})))
        |> assign(:custom_emojis, Chat.list_custom_emojis(server.id))
        |> assign(:raid_alert, server.raid_mode_active)
        |> stream(:messages, [], reset: true)
      else
        # Track presence
        presence_topic = "presence:server:#{server.id}"
        Phoenix.PubSub.subscribe(ChatApp.PubSub, presence_topic)

        if connected?(socket) do
          Presence.track(self(), presence_topic, to_string(user.id), %{
            username: user.username || user.email,
            status: "online"
          })
        end

        online_ids = presence_user_ids(presence_topic)
        user_statuses = presence_statuses(presence_topic)

        # Subscribe to admin topic for raid alerts
        Phoenix.PubSub.subscribe(ChatApp.PubSub, "server:#{server.id}:admin")

        # Subscribe to all voice channel topics for this server
        voice_channels = Enum.filter(channels, &(&1.type == "voice"))

        for vc <- voice_channels do
          Phoenix.PubSub.subscribe(ChatApp.PubSub, "voice:#{vc.id}")
        end

        voice_users = build_voice_users(voice_channels)

        # Only load messages/subscribe for text channels
        {messages, reply_counts, unread_counts, mention_counts} =
          if channel.type == "text" do
            Phoenix.PubSub.subscribe(ChatApp.PubSub, "channel:#{channel.id}")
            msgs = Chat.list_messages(channel.id, limit: 50)
            rc = Chat.count_replies(Enum.map(msgs, & &1.id))
            Chat.mark_channel_read(user.id, channel.id)
            uc = Chat.unread_counts_for_server(user.id, server.id)

            mc =
              Chat.mention_counts_for_server(user.id, server.id, user.username || user.email)

            {msgs, rc, uc, mc}
          else
            {[], %{}, Chat.unread_counts_for_server(user.id, server.id),
             Chat.mention_counts_for_server(user.id, server.id, user.username || user.email)}
          end

        oldest_id =
          case messages do
            [first | _] -> first.id
            [] -> nil
          end

        socket
        |> assign(:server, server)
        |> assign(:channels, channels)
        |> assign(:channel, channel)
        |> assign(:members, members)
        |> assign(:membership, membership)
        |> assign(:roles, roles)
        |> assign(:bans, [])
        |> assign(:online_user_ids, online_ids)
        |> assign(:user_statuses, user_statuses)
        |> assign(:settings_server_form, to_form(Server.changeset(server, %{})))
        |> assign(:replying_to, nil)
        |> assign(:reply_counts, reply_counts)
        |> assign(:thread_parent, nil)
        |> assign(:thread_messages, [])
        |> assign(:unread_counts, unread_counts)
        |> assign(:mention_counts, mention_counts)
        |> assign(:voice_users, voice_users)
        |> assign(:typing_users, %{})
        |> assign(:custom_emojis, custom_emojis)
        |> assign(:oldest_message_id, oldest_id)
        |> assign(:has_more_messages, length(messages) == 50)
        |> assign(:nsfw_pending_channel, nil)
        |> assign(:raid_alert, server.raid_mode_active)
        |> stream(:messages, messages, reset: true)
      end

      # close NSFW else
    else
      socket
      |> put_flash(:error, "You are not a member of this server.")
      |> push_navigate(to: ~p"/chat")
    end
  end

  defp load_server_auto_channel(socket, user, server_id) do
    server = Chat.get_server!(server_id)
    membership = Chat.get_membership(user.id, server.id)

    if membership do
      channels = Chat.list_channels(server.id)
      first_text = Enum.find(channels, fn c -> c.type == "text" end)

      if first_text do
        # Load the channel directly instead of push_navigate to avoid double navigation flash
        load_server_and_channel(socket, user, server_id, first_text.id)
      else
        members = Chat.list_members(server.id)
        roles = Chat.list_roles(server.id)
        custom_emojis = Chat.list_custom_emojis(server.id)

        socket
        |> assign(:server, server)
        |> assign(:channels, channels)
        |> assign(:channel, nil)
        |> assign(:members, members)
        |> assign(:membership, membership)
        |> assign(:roles, roles)
        |> assign(:bans, [])
        |> assign(:custom_emojis, custom_emojis)
        |> assign(:settings_server_form, to_form(Server.changeset(server, %{})))
        |> stream(:messages, [], reset: true)
      end
    else
      socket
      |> put_flash(:error, "You are not a member of this server.")
      |> push_navigate(to: ~p"/chat")
    end
  end

  ## Mobile Drawer Events

  @impl true
  def handle_event("toggle_mobile_sidebar", _, socket) do
    {:noreply,
     socket
     |> assign(:mobile_sidebar_open, !socket.assigns.mobile_sidebar_open)
     |> assign(:mobile_members_open, false)}
  end

  def handle_event("close_mobile_sidebar", _, socket) do
    {:noreply, assign(socket, :mobile_sidebar_open, false)}
  end

  def handle_event("toggle_mobile_members", _, socket) do
    {:noreply,
     socket
     |> assign(:mobile_members_open, !socket.assigns.mobile_members_open)
     |> assign(:mobile_sidebar_open, false)}
  end

  def handle_event("close_mobile_members", _, socket) do
    {:noreply, assign(socket, :mobile_members_open, false)}
  end

  ## Idle Detection

  def handle_event("user_idle", _, socket) do
    update_presence_status(socket, "idle")
    {:noreply, socket}
  end

  def handle_event("user_active", _, socket) do
    update_presence_status(socket, "online")
    {:noreply, socket}
  end

  def handle_event("set_status", %{"status" => status}, socket)
      when status in ["online", "idle", "dnd"] do
    update_presence_status(socket, status)
    {:noreply, socket}
  end

  ## Pagination

  def handle_event("load_more", _params, socket) do
    channel = socket.assigns.channel

    case socket.assigns do
      %{oldest_message_id: nil} ->
        {:noreply, socket}

      %{oldest_message_id: oldest_id} ->
        older_messages = Chat.list_messages(channel.id, before_id: oldest_id, limit: 50)

        new_oldest =
          case older_messages do
            [first | _] -> first.id
            [] -> nil
          end

        socket =
          socket
          |> assign(:oldest_message_id, new_oldest)
          |> assign(:has_more_messages, length(older_messages) == 50)

        socket =
          Enum.reduce(older_messages, socket, fn msg, acc ->
            stream_insert(acc, :messages, msg, at: 0)
          end)

        {:noreply, socket}
    end
  end

  ## Events

  def handle_event("send_message", %{"message" => message_params}, socket) do
    user = socket.assigns.current_scope.user
    channel = socket.assigns.channel

    membership = socket.assigns.membership
    server = socket.assigns.server

    is_moderator =
      membership && Permissions.has?(membership.role.permissions, Permissions.moderate())

    # Check pipeline: timeout → rate limit → mention spam → automod
    with :ok <- check_timeout(server, user),
         :ok <- RateLimiter.check_message_rate(user.id, channel.id),
         :ok <-
           Moderation.check_mentions(message_params["content"], user.id, channel.id,
             moderator: is_moderator
           ),
         :ok <- check_automod(message_params["content"], server) do
      # Consume uploaded files with content scanning
      uploaded_files =
        consume_uploaded_entries(socket, :attachment, fn %{path: path}, entry ->
          file_binary = File.read!(path)

          case ContentScanner.scan(file_binary) do
            {:error, :infected, _threat} ->
              {:ok, :infected}

            _ ->
              filename = "#{System.unique_integer([:positive])}-#{entry.client_name}"
              dest = Path.join(["priv/static/uploads", filename])
              File.mkdir_p!(Path.dirname(dest))
              File.cp!(path, dest)

              {:ok,
               %{
                 url: ~p"/uploads/#{filename}",
                 filename: entry.client_name,
                 content_type: entry.client_type
               }}
          end
        end)

      # Check if any file was infected
      if Enum.any?(uploaded_files, &(&1 == :infected)) do
        {:noreply, put_flash(socket, :error, "File rejected: malware detected.")}
      else
        # Merge attachment info into message params
        message_params =
          case uploaded_files do
            [%{url: url, filename: fname, content_type: ctype} | _] ->
              Map.merge(message_params, %{
                "attachment_url" => url,
                "attachment_filename" => fname,
                "attachment_content_type" => ctype
              })

            _ ->
              message_params
          end

        # Add reply_to_id if replying
        message_params =
          case socket.assigns.replying_to do
            %{id: reply_id} -> Map.put(message_params, "reply_to_id", reply_id)
            _ -> message_params
          end

        case Chat.create_message(message_params, channel, user) do
          {:ok, message} ->
            Phoenix.PubSub.broadcast(
              ChatApp.PubSub,
              "channel:#{channel.id}",
              {:new_message, message}
            )

            # Fetch link previews asynchronously
            ChatApp.Chat.LinkPreviewFetcher.fetch_for_message(message)

            {:noreply,
             socket
             |> assign(:replying_to, nil)
             |> assign(:message_form, to_form(Message.changeset(%Message{}, %{})))
             |> push_event("message_sent", %{})}

          {:error, changeset} ->
            {:noreply, assign(socket, :message_form, to_form(changeset))}
        end
      end

      # close infected check else
    else
      {:error, :rate_limited} ->
        {:noreply, put_flash(socket, :error, "You're sending messages too fast. Slow down.")}

      {:error, :mention_spam} ->
        {:noreply, put_flash(socket, :error, "Too many mentions in one message.")}

      {:error, :timed_out, timeout} ->
        remaining = DateTime.diff(timeout.expires_at, DateTime.utc_now(), :second)

        {:noreply,
         put_flash(socket, :error, "You are timed out for #{format_duration(remaining)}.")}

      {:error, :automod_blocked, rule} ->
        {:noreply, put_flash(socket, :error, "Blocked by AutoMod: #{rule.name}")}
    end
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :attachment, ref)}
  end

  def handle_event("typing", _, socket) do
    user = socket.assigns.current_scope.user
    channel = socket.assigns.channel

    if channel do
      Phoenix.PubSub.broadcast(
        ChatApp.PubSub,
        "channel:#{channel.id}",
        {:user_typing, user.id, user.username || user.email}
      )
    end

    {:noreply, socket}
  end

  def handle_event("edit_message", %{"id" => id}, socket) do
    message = Chat.get_message!(id)

    socket =
      socket
      |> assign(:editing_message_id, message.id)
      |> assign(:edit_form, to_form(Message.changeset(message, %{})))

    {:noreply, socket}
  end

  def handle_event("cancel_edit", _, socket) do
    {:noreply, socket |> assign(:editing_message_id, nil) |> assign(:edit_form, nil)}
  end

  def handle_event("save_edit", %{"message" => message_params}, socket) do
    message = Chat.get_message!(socket.assigns.editing_message_id)
    user = socket.assigns.current_scope.user

    if message.user_id == user.id do
      case Chat.update_message(message, message_params) do
        {:ok, updated} ->
          Phoenix.PubSub.broadcast(
            ChatApp.PubSub,
            "channel:#{updated.channel_id}",
            {:message_updated, updated}
          )

          {:noreply, socket |> assign(:editing_message_id, nil) |> assign(:edit_form, nil)}

        {:error, changeset} ->
          {:noreply, assign(socket, :edit_form, to_form(changeset))}
      end
    else
      {:noreply, put_flash(socket, :error, "You can only edit your own messages.")}
    end
  end

  def handle_event("delete_message", %{"id" => id}, socket) do
    message = Chat.get_message!(id)
    user = socket.assigns.current_scope.user
    membership = socket.assigns.membership

    can_delete =
      message.user_id == user.id ||
        has_permission?(membership, Permissions.manage_messages())

    if can_delete do
      channel_id = message.channel_id
      {:ok, _} = Chat.delete_message(message)

      Phoenix.PubSub.broadcast(
        ChatApp.PubSub,
        "channel:#{channel_id}",
        {:message_deleted, message}
      )

      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "You cannot delete this message.")}
    end
  end

  ## Edit History

  def handle_event("show_edit_history", %{"message-id" => message_id}, socket) do
    versions = Chat.list_message_versions(String.to_integer(message_id))

    {:noreply,
     socket
     |> assign(:edit_history_message_id, String.to_integer(message_id))
     |> assign(:edit_history_versions, versions)}
  end

  def handle_event("close_edit_history", _params, socket) do
    {:noreply,
     socket
     |> assign(:edit_history_message_id, nil)
     |> assign(:edit_history_versions, [])}
  end

  ## Emoji Reactions

  def handle_event("toggle_reaction", %{"message-id" => "input", "emoji" => emoji}, socket) do
    {:noreply,
     socket
     |> push_event("insert_emoji", %{emoji: emoji})
     |> assign(:emoji_picker_message_id, nil)}
  end

  def handle_event("toggle_reaction", %{"message-id" => message_id, "emoji" => emoji}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.toggle_reaction(String.to_integer(message_id), user.id, emoji) do
      {:ok, message} ->
        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "channel:#{message.channel_id}",
          {:message_updated, message}
        )

        {:noreply, assign(socket, :emoji_picker_message_id, nil)}

      {:error, _} ->
        {:noreply, socket}
    end
  end

  def handle_event("open_emoji_picker", %{"message-id" => message_id}, socket) do
    {:noreply, assign(socket, :emoji_picker_message_id, String.to_integer(message_id))}
  end

  def handle_event("open_input_emoji_picker", _, socket) do
    {:noreply, assign(socket, :emoji_picker_message_id, :input)}
  end

  def handle_event("close_emoji_picker", _, socket) do
    {:noreply, assign(socket, :emoji_picker_message_id, nil)}
  end

  ## Confirmation Modal

  def handle_event("request_confirm", params, socket) do
    {:noreply,
     socket
     |> assign(:confirm_title, params["title"] || "Are you sure?")
     |> assign(:confirm_message, params["message"] || "")
     |> assign(:confirm_event, params["event"])
     |> assign(:confirm_params, params["params"] || %{})
     |> assign(:confirm_danger, params["danger"] == "true")}
  end

  ## Message Pinning

  def handle_event("pin_message", %{"id" => id}, socket) do
    message = Chat.get_message!(id)
    user = socket.assigns.current_scope.user
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_messages()) do
      case Chat.pin_message(message, user.id) do
        {:ok, updated} ->
          Phoenix.PubSub.broadcast(
            ChatApp.PubSub,
            "channel:#{updated.channel_id}",
            {:message_updated, updated}
          )

          {:noreply, socket}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to pin message.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to pin messages.")}
    end
  end

  def handle_event("unpin_message", %{"id" => id}, socket) do
    message = Chat.get_message!(id)
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_messages()) do
      case Chat.unpin_message(message) do
        {:ok, updated} ->
          Phoenix.PubSub.broadcast(
            ChatApp.PubSub,
            "channel:#{updated.channel_id}",
            {:message_updated, updated}
          )

          {:noreply, socket}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to unpin message.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to unpin messages.")}
    end
  end

  def handle_event("open_pins", _, socket) do
    channel = socket.assigns.channel

    if channel do
      pinned = Chat.list_pinned_messages(channel.id)
      {:noreply, assign(socket, pins_open: true, pinned_messages: pinned)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("close_pins", _, socket) do
    {:noreply, assign(socket, pins_open: false, pinned_messages: [])}
  end

  ## Replies & Threads

  def handle_event("reply_to", %{"id" => id}, socket) do
    message = Chat.get_message!(id)
    {:noreply, assign(socket, :replying_to, message)}
  end

  def handle_event("cancel_reply", _, socket) do
    {:noreply, assign(socket, :replying_to, nil)}
  end

  def handle_event("open_thread", %{"id" => id}, socket) do
    parent = Chat.get_message!(id)
    thread = Chat.list_thread(parent.id)
    {:noreply, assign(socket, thread_parent: parent, thread_messages: thread)}
  end

  def handle_event("close_thread", _, socket) do
    {:noreply, assign(socket, thread_parent: nil, thread_messages: [])}
  end

  ## Search

  def handle_event("open_search", _, socket) do
    {:noreply,
     socket
     |> assign(:search_open, true)
     |> assign(:search_query, "")
     |> assign(:search_results, [])
     |> assign(:search_channel_id, nil)
     |> assign(:search_user_id, nil)
     |> assign(:search_from_date, nil)
     |> assign(:search_to_date, nil)}
  end

  def handle_event("close_search", _, socket) do
    {:noreply, assign(socket, :search_open, false)}
  end

  def handle_event("search_messages", %{"query" => query} = params, socket) do
    server = socket.assigns.server

    channel_id =
      case params["channel_id"] do
        "" -> nil
        nil -> nil
        id -> String.to_integer(id)
      end

    user_id =
      case params["user_id"] do
        "" -> nil
        nil -> nil
        id -> String.to_integer(id)
      end

    from_date = parse_date_param(params["from_date"])
    to_date = parse_date_param(params["to_date"])

    results =
      if server && String.length(String.trim(query)) >= 2 do
        Chat.search_messages(server.id, query,
          channel_id: channel_id,
          user_id: user_id,
          from_date: from_date,
          to_date: to_date
        )
      else
        []
      end

    {:noreply,
     socket
     |> assign(:search_query, query)
     |> assign(:search_results, results)
     |> assign(:search_channel_id, channel_id)
     |> assign(:search_user_id, user_id)
     |> assign(:search_from_date, params["from_date"])
     |> assign(:search_to_date, params["to_date"])}
  end

  def handle_event("create_server", %{"server" => server_params}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.create_server(server_params, user) do
      {:ok, server} ->
        servers = Chat.list_servers_for_user(user.id)

        socket =
          socket
          |> assign(:servers, servers)
          |> assign(:server_form, to_form(Server.changeset(%Server{}, %{})))
          |> push_navigate(to: ~p"/chat/servers/#{server.id}")

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign(socket, :server_form, to_form(changeset))}
    end
  end

  def handle_event("create_channel", %{"channel" => channel_params}, socket) do
    server = socket.assigns.server

    case Chat.create_channel(channel_params, server) do
      {:ok, channel} ->
        channels = Chat.list_channels(server.id)

        socket =
          socket
          |> assign(:channels, channels)
          |> assign(:channel_form, to_form(Channel.changeset(%Channel{}, %{})))
          |> push_navigate(to: ~p"/chat/servers/#{server.id}/channels/#{channel.id}")

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign(socket, :channel_form, to_form(changeset))}
    end
  end

  def handle_event("delete_channel", %{"id" => id}, socket) do
    channel = Chat.get_channel!(id)
    server = socket.assigns.server
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_channels()) do
      {:ok, _} = Chat.delete_channel(channel)
      channels = Chat.list_channels(server.id)

      socket =
        socket
        |> assign(:channels, channels)
        |> put_flash(:info, "Channel ##{channel.name} deleted.")

      # If we deleted the current channel, navigate to the server
      if socket.assigns.channel && socket.assigns.channel.id == channel.id do
        {:noreply, push_navigate(socket, to: ~p"/chat/servers/#{server.id}")}
      else
        {:noreply, socket}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to delete channels.")}
    end
  end

  def handle_event("move_channel", %{"id" => id, "direction" => dir}, socket) do
    channel = Chat.get_channel!(id)
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_channels()) do
      direction = if dir == "up", do: :up, else: :down
      Chat.move_channel(channel, direction)
      channels = Chat.list_channels(socket.assigns.server.id)
      {:noreply, assign(socket, :channels, channels)}
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage channels.")}
    end
  end

  def handle_event("edit_channel", %{"id" => id}, socket) do
    channel = Chat.get_channel!(id)

    socket =
      socket
      |> assign(:editing_channel_id, channel.id)
      |> assign(:edit_channel_form, to_form(Channel.changeset(channel, %{})))

    {:noreply, socket}
  end

  def handle_event("cancel_edit_channel", _, socket) do
    {:noreply, socket |> assign(:editing_channel_id, nil) |> assign(:edit_channel_form, nil)}
  end

  def handle_event("save_edit_channel", %{"channel" => channel_params}, socket) do
    channel = Chat.get_channel!(socket.assigns.editing_channel_id)
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_channels()) do
      case Chat.update_channel(channel, channel_params) do
        {:ok, _updated} ->
          server = socket.assigns.server
          channels = Chat.list_channels(server.id)

          {:noreply,
           socket
           |> assign(:channels, channels)
           |> assign(:editing_channel_id, nil)
           |> assign(:edit_channel_form, nil)}

        {:error, changeset} ->
          {:noreply, assign(socket, :edit_channel_form, to_form(changeset))}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to edit channels.")}
    end
  end

  def handle_event("update_channel_bitrate", %{"value" => bitrate_str}, socket) do
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_channels()) do
      channel = socket.assigns.channel

      case Chat.update_channel(channel, %{bitrate: String.to_integer(bitrate_str)}) do
        {:ok, updated_channel} ->
          {:noreply, assign(socket, :channel, updated_channel)}

        {:error, _changeset} ->
          {:noreply, put_flash(socket, :error, "Invalid bitrate.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to change bitrate.")}
    end
  end

  def handle_event("leave_server", _, socket) do
    user = socket.assigns.current_scope.user
    server = socket.assigns.server
    membership = Chat.get_membership(user.id, server.id)

    if membership.role.name == "owner" do
      {:noreply, put_flash(socket, :error, "Server owners cannot leave their server.")}
    else
      Chat.delete_membership(membership)
      servers = Chat.list_servers_for_user(user.id)

      socket =
        socket
        |> assign(:servers, servers)
        |> put_flash(:info, "You left the server.")
        |> push_navigate(to: ~p"/chat")

      {:noreply, socket}
    end
  end

  def handle_event(
        "assign_role",
        %{"membership-id" => membership_id, "role-id" => role_id},
        socket
      ) do
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_members()) do
      target_membership = Enum.find(socket.assigns.members, &(to_string(&1.id) == membership_id))
      role = Chat.get_role!(role_id)

      # Prevent changing the owner's role
      if target_membership && target_membership.role.name == "owner" do
        {:noreply, put_flash(socket, :error, "Cannot change the server owner's role.")}
      else
        case Chat.update_membership_role(target_membership, role) do
          {:ok, _} ->
            members = Chat.list_members(socket.assigns.server.id)
            {:noreply, assign(socket, :members, members)}

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "Failed to update role.")}
        end
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage members.")}
    end
  end

  def handle_event("kick_member", %{"membership_id" => membership_id}, socket) do
    membership = socket.assigns.membership

    if has_permission?(membership, Permissions.manage_members()) do
      target = Enum.find(socket.assigns.members, &(to_string(&1.id) == membership_id))

      cond do
        target == nil ->
          {:noreply, put_flash(socket, :error, "Member not found.")}

        target.role.name == "owner" ->
          {:noreply, put_flash(socket, :error, "Cannot kick the server owner.")}

        target.role.position <= membership.role.position && membership.role.name != "owner" ->
          {:noreply, put_flash(socket, :error, "Cannot kick members with equal or higher roles.")}

        true ->
          Chat.delete_membership(target)
          members = Chat.list_members(socket.assigns.server.id)
          {:noreply, assign(socket, :members, members)}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to kick members.")}
    end
  end

  ## Server Settings Events

  def handle_event("open_settings", _, socket) do
    server = socket.assigns.server
    bans = Chat.list_bans(server.id)
    {:noreply, assign(socket, bans: bans, settings_tab: "general")}
  end

  def handle_event("switch_settings_tab", %{"tab" => tab}, socket) do
    server = socket.assigns.server

    socket =
      case tab do
        "audit_log" ->
          logs = Moderation.list_audit_logs(server.id, limit: 50)
          assign(socket, :audit_logs, logs)

        "automod" ->
          rules = Moderation.list_automod_rules(server.id)
          assign(socket, :automod_rules, rules)

        "reports" ->
          reports = Moderation.list_reports(server.id)
          assign(socket, :reports, reports)

        _ ->
          socket
      end

    {:noreply, assign(socket, :settings_tab, tab)}
  end

  ## Timeout Events

  def handle_event("timeout_member", params, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      user_id = String.to_integer(params["user-id"])
      duration = params["duration"] || "5m"
      reason = params["reason"]
      server = socket.assigns.server
      moderator = socket.assigns.current_scope.user

      case Moderation.timeout_user(server.id, user_id, moderator.id, duration, reason) do
        {:ok, _timeout} ->
          members = Chat.list_members(server.id)
          {:noreply, socket |> assign(:members, members) |> put_flash(:info, "User timed out.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not timeout user.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to timeout members.")}
    end
  end

  def handle_event("remove_timeout", %{"user-id" => user_id_str}, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      user_id = String.to_integer(user_id_str)
      server = socket.assigns.server
      Moderation.remove_timeout(server.id, user_id)
      {:noreply, put_flash(socket, :info, "Timeout removed.")}
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage timeouts.")}
    end
  end

  ## AutoMod Events

  def handle_event("create_automod_rule", params, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      server = socket.assigns.server

      attrs = %{
        "name" => params["name"],
        "type" => params["type"],
        "pattern" => params["pattern"],
        "action" => params["action"] || "block",
        "server_id" => server.id
      }

      case Moderation.create_automod_rule(attrs) do
        {:ok, _rule} ->
          rules = Moderation.list_automod_rules(server.id)
          {:noreply, socket |> assign(:automod_rules, rules) |> put_flash(:info, "Rule created.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not create rule.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage AutoMod.")}
    end
  end

  def handle_event("toggle_automod_rule", %{"id" => id_str}, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      rule = Moderation.get_automod_rule!(String.to_integer(id_str))
      {:ok, _} = Moderation.toggle_automod_rule(rule)
      rules = Moderation.list_automod_rules(socket.assigns.server.id)
      {:noreply, assign(socket, :automod_rules, rules)}
    else
      {:noreply, put_flash(socket, :error, "You don't have permission.")}
    end
  end

  def handle_event("delete_automod_rule", %{"id" => id_str}, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      rule = Moderation.get_automod_rule!(String.to_integer(id_str))
      {:ok, _} = Moderation.delete_automod_rule(rule)
      rules = Moderation.list_automod_rules(socket.assigns.server.id)
      {:noreply, socket |> assign(:automod_rules, rules) |> put_flash(:info, "Rule deleted.")}
    else
      {:noreply, put_flash(socket, :error, "You don't have permission.")}
    end
  end

  ## Report Events

  def handle_event("report_user", params, socket) do
    user = socket.assigns.current_scope.user
    server = socket.assigns.server

    attrs = %{
      "server_id" => server.id,
      "reporter_id" => user.id,
      "reported_user_id" => String.to_integer(params["user-id"]),
      "reason" => params["reason"] || "other",
      "description" => params["description"]
    }

    case Moderation.create_report(attrs) do
      {:ok, _} ->
        {:noreply, socket |> assign(:popover_user, nil) |> put_flash(:info, "Report submitted.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not submit report.")}
    end
  end

  def handle_event("report_message", params, socket) do
    user = socket.assigns.current_scope.user
    server = socket.assigns.server
    message = Chat.get_message!(String.to_integer(params["message-id"]))

    attrs = %{
      "server_id" => server.id,
      "reporter_id" => user.id,
      "reported_user_id" => message.user_id,
      "message_id" => message.id,
      "reason" => params["reason"] || "other",
      "description" => params["description"]
    }

    case Moderation.create_report(attrs) do
      {:ok, _} -> {:noreply, put_flash(socket, :info, "Message reported.")}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Could not submit report.")}
    end
  end

  def handle_event("resolve_report", params, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      user = socket.assigns.current_scope.user
      report_id = String.to_integer(params["report-id"])

      case Moderation.resolve_report(report_id, user.id, params) do
        {:ok, _} ->
          reports = Moderation.list_reports(socket.assigns.server.id)
          {:noreply, socket |> assign(:reports, reports) |> put_flash(:info, "Report resolved.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not resolve report.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage reports.")}
    end
  end

  ## Purge Events

  def handle_event("purge_messages", params, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      channel = socket.assigns.channel
      count = String.to_integer(params["count"] || "10")
      user_id = if params["user-id"], do: String.to_integer(params["user-id"])
      moderator = socket.assigns.current_scope.user

      {:ok, deleted} = Moderation.purge_messages(channel.id, count: count, user_id: user_id)

      Moderation.log_action(socket.assigns.server.id, moderator.id, "messages_purged",
        target_type: "channel",
        target_id: channel.id,
        metadata: %{count: deleted}
      )

      {:noreply, put_flash(socket, :info, "Purged #{deleted} messages.")}
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to purge messages.")}
    end
  end

  ## NSFW Confirmation

  def handle_event("confirm_nsfw", _params, socket) do
    pending = socket.assigns.nsfw_pending_channel

    if pending do
      user = socket.assigns.current_scope.user
      server = socket.assigns.server

      socket =
        socket
        |> assign(:nsfw_confirmed, MapSet.put(socket.assigns.nsfw_confirmed, pending.id))
        |> assign(:nsfw_pending_channel, nil)
        |> load_server_and_channel(user, server.id, pending.id)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event("decline_nsfw", _params, socket) do
    server = socket.assigns.server

    socket =
      socket
      |> assign(:nsfw_pending_channel, nil)

    # Navigate to first non-NSFW text channel
    if server do
      channels = Chat.list_channels(server.id)
      safe_channel = Enum.find(channels, fn c -> c.type == "text" && !c.nsfw end)

      if safe_channel do
        {:noreply,
         push_navigate(socket, to: ~p"/chat/servers/#{server.id}/channels/#{safe_channel.id}")}
      else
        {:noreply, push_navigate(socket, to: ~p"/chat/servers/#{server.id}")}
      end
    else
      {:noreply, push_navigate(socket, to: ~p"/chat")}
    end
  end

  ## Anti-Raid

  def handle_event("toggle_anti_raid", _params, socket) do
    server = socket.assigns.server
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      new_val = !server.anti_raid_enabled
      {:ok, updated} = Chat.update_server(server, %{anti_raid_enabled: new_val})

      {:noreply,
       socket
       |> assign(:server, updated)
       |> assign(:settings_server_form, to_form(Server.changeset(updated, %{})))}
    else
      {:noreply, put_flash(socket, :error, "No permission.")}
    end
  end

  def handle_event("deactivate_raid_mode", _params, socket) do
    server = socket.assigns.server
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      {:ok, updated} = Moderation.deactivate_raid_mode(server.id)
      {:noreply, socket |> assign(:server, updated) |> assign(:raid_alert, false)}
    else
      {:noreply, put_flash(socket, :error, "No permission.")}
    end
  end

  def handle_event("update_server", %{"server" => server_params}, socket) do
    server = socket.assigns.server
    membership = socket.assigns.membership

    if membership.role.name == "owner" do
      case Chat.update_server(server, server_params) do
        {:ok, updated_server} ->
          servers = Chat.list_servers_for_user(socket.assigns.current_scope.user.id)

          {:noreply,
           socket
           |> assign(:server, updated_server)
           |> assign(:servers, servers)
           |> assign(:settings_server_form, to_form(Server.changeset(updated_server, %{})))
           |> put_flash(:info, "Server updated.")}

        {:error, changeset} ->
          {:noreply, assign(socket, :settings_server_form, to_form(changeset))}
      end
    else
      {:noreply, put_flash(socket, :error, "Only the server owner can update settings.")}
    end
  end

  def handle_event("regenerate_invite", _, socket) do
    server = socket.assigns.server
    membership = socket.assigns.membership

    if membership.role.name == "owner" do
      case Chat.regenerate_invite_code(server) do
        {:ok, updated_server} ->
          {:noreply,
           socket
           |> assign(:server, updated_server)
           |> put_flash(:info, "Invite code regenerated.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to regenerate invite code.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Only the server owner can regenerate invite codes.")}
    end
  end

  def handle_event("transfer_ownership", %{"new-owner-id" => new_owner_membership_id}, socket) do
    membership = socket.assigns.membership
    server = socket.assigns.server

    if membership.role.name == "owner" do
      target = Enum.find(socket.assigns.members, &(to_string(&1.id) == new_owner_membership_id))

      if target && target.id != membership.id do
        case Chat.transfer_ownership(server, target, membership) do
          {:ok, _} ->
            server = Chat.get_server!(server.id)
            members = Chat.list_members(server.id)

            updated_membership =
              Chat.get_membership(socket.assigns.current_scope.user.id, server.id)

            {:noreply,
             socket
             |> assign(:server, server)
             |> assign(:members, members)
             |> assign(:membership, updated_membership)
             |> put_flash(
               :info,
               "Ownership transferred to #{target.user.username || target.user.email}."
             )}

          {:error, _, _, _} ->
            {:noreply, put_flash(socket, :error, "Failed to transfer ownership.")}
        end
      else
        {:noreply, put_flash(socket, :error, "Invalid transfer target.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Only the server owner can transfer ownership.")}
    end
  end

  def handle_event("delete_server", _, socket) do
    server = socket.assigns.server
    membership = socket.assigns.membership

    if membership.role.name == "owner" do
      {:ok, _} = Chat.delete_server(server)
      servers = Chat.list_servers_for_user(socket.assigns.current_scope.user.id)

      {:noreply,
       socket
       |> assign(:servers, servers)
       |> put_flash(:info, "Server \"#{server.name}\" deleted.")
       |> push_navigate(to: ~p"/chat")}
    else
      {:noreply, put_flash(socket, :error, "Only the server owner can delete the server.")}
    end
  end

  def handle_event("ban_member", %{"membership_id" => membership_id}, socket) do
    membership = socket.assigns.membership
    server = socket.assigns.server

    if has_permission?(membership, Permissions.manage_members()) do
      target = Enum.find(socket.assigns.members, &(to_string(&1.id) == membership_id))

      cond do
        target == nil ->
          {:noreply, put_flash(socket, :error, "Member not found.")}

        target.role.name == "owner" ->
          {:noreply, put_flash(socket, :error, "Cannot ban the server owner.")}

        target.role.position <= membership.role.position && membership.role.name != "owner" ->
          {:noreply, put_flash(socket, :error, "Cannot ban members with equal or higher roles.")}

        true ->
          user = socket.assigns.current_scope.user
          {:ok, _} = Chat.ban_member(server, target.user_id, user.id)
          members = Chat.list_members(server.id)
          bans = Chat.list_bans(server.id)

          {:noreply,
           socket
           |> assign(:members, members)
           |> assign(:bans, bans)
           |> put_flash(:info, "#{target.user.username || target.user.email} has been banned.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to ban members.")}
    end
  end

  def handle_event("unban_member", %{"user-id" => user_id}, socket) do
    membership = socket.assigns.membership
    server = socket.assigns.server

    if has_permission?(membership, Permissions.manage_members()) do
      case Chat.unban_member(server.id, String.to_integer(user_id)) do
        {:ok, _} ->
          bans = Chat.list_bans(server.id)
          {:noreply, assign(socket, :bans, bans)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to unban user.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to unban members.")}
    end
  end

  ## Custom Emoji Events

  def handle_event("validate_emoji_upload", %{"emoji_name" => name}, socket) do
    {:noreply, assign(socket, :emoji_name, name)}
  end

  def handle_event("validate_emoji_upload", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("upload_custom_emoji", %{"emoji_name" => name}, socket) do
    server = socket.assigns.server

    uploaded_files =
      consume_uploaded_entries(socket, :custom_emoji, fn %{path: path}, entry ->
        dest =
          Path.join(["priv/static/uploads/emoji", "#{server.id}_#{name}_#{entry.client_name}"])

        File.mkdir_p!(Path.dirname(dest))
        File.cp!(path, dest)
        {:ok, "/uploads/emoji/#{server.id}_#{name}_#{entry.client_name}"}
      end)

    case uploaded_files do
      [image_path | _] ->
        case Chat.create_custom_emoji(%{
               name: name,
               image_path: image_path,
               server_id: server.id,
               uploaded_by: socket.assigns.current_scope.user.id
             }) do
          {:ok, _emoji} ->
            custom_emojis = Chat.list_custom_emojis(server.id)

            {:noreply, socket |> assign(:custom_emojis, custom_emojis) |> assign(:emoji_name, "")}

          {:error, _changeset} ->
            {:noreply, put_flash(socket, :error, "Failed to create emoji")}
        end

      [] ->
        {:noreply, put_flash(socket, :error, "Please select an image")}
    end
  end

  def handle_event("delete_custom_emoji", %{"id" => id}, socket) do
    emoji = Chat.get_custom_emoji!(id)
    Chat.delete_custom_emoji(emoji)
    custom_emojis = Chat.list_custom_emojis(socket.assigns.server.id)
    {:noreply, assign(socket, :custom_emojis, custom_emojis)}
  end

  ## Voice Chat Events

  def handle_event("join_voice", %{"channel-id" => channel_id_str}, socket) do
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

  def handle_event("leave_voice", _, socket) do
    socket =
      socket
      |> maybe_leave_voice()
      |> push_event("voice_stop", %{})

    {:noreply, socket}
  end

  def handle_event("toggle_mute", _, socket) do
    voice_state = socket.assigns.voice_state
    new_muted = !voice_state.muted

    voice_state = %{voice_state | muted: new_muted}
    socket = update_voice_presence(socket, voice_state)

    {:noreply,
     socket
     |> assign(:voice_state, voice_state)
     |> push_event("voice_mute", %{muted: new_muted})}
  end

  def handle_event("toggle_deafen", _, socket) do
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

  def handle_event("voice_speaking", %{"speaking" => speaking}, socket) do
    voice_state = %{socket.assigns.voice_state | speaking: speaking}
    socket = update_voice_presence(socket, voice_state)
    {:noreply, assign(socket, :voice_state, voice_state)}
  end

  def handle_event("voice_connection_state", %{"state" => state}, socket) do
    {:noreply, assign(socket, :voice_connection_state, String.to_atom(state))}
  end

  def handle_event("sdp_answer", %{"sdp" => sdp_json}, socket) do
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

  def handle_event("ice_candidate", %{"candidate" => candidate_json}, socket) do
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

  def handle_event("camera_toggled", %{"enabled" => enabled}, socket) do
    if socket.assigns[:voice_channel_id] do
      channel_id = socket.assigns.voice_channel_id
      user = socket.assigns.current_scope.user

      Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
        Map.put(meta, :camera, enabled)
      end)
    end

    {:noreply, assign(socket, :camera_enabled, enabled)}
  end

  def handle_event("screen_share_toggled", %{"enabled" => enabled}, socket) do
    if socket.assigns[:voice_channel_id] do
      channel_id = socket.assigns.voice_channel_id
      user = socket.assigns.current_scope.user

      Presence.update(self(), "voice:#{channel_id}", to_string(user.id), fn meta ->
        Map.put(meta, :screen_sharing, enabled)
      end)
    end

    {:noreply, assign(socket, :screen_sharing, enabled)}
  end

  def handle_event("noise_suppression_toggled", %{"enabled" => enabled}, socket) do
    {:noreply, assign(socket, :noise_suppression_enabled, enabled)}
  end

  def handle_event("voice_ping", %{"rtt" => rtt}, socket) do
    {:noreply, assign(socket, :voice_ping, rtt)}
  end

  def handle_event("voice_reconnecting", %{"attempt" => _attempt}, socket) do
    {:noreply, assign(socket, :voice_connection_state, "reconnecting")}
  end

  def handle_event("voice_reconnected", _, socket) do
    {:noreply, assign(socket, :voice_connection_state, "connected")}
  end

  def handle_event("voice_reconnect_failed", _, socket) do
    socket = maybe_leave_voice(socket)
    {:noreply, put_flash(socket, :error, "Voice connection lost. Please rejoin.")}
  end

  ## User Profile Popover

  def handle_event("show_user_popover", %{"user-id" => user_id}, socket) do
    user = Accounts.get_user!(user_id)
    member = Enum.find(socket.assigns.members, fn m -> m.user_id == user.id end)
    {:noreply, assign(socket, :popover_user, %{user: user, member: member})}
  end

  def handle_event("close_user_popover", _, socket) do
    {:noreply, assign(socket, :popover_user, nil)}
  end

  def handle_event("block_user", %{"user-id" => user_id_str}, socket) do
    user = socket.assigns.current_scope.user
    target_id = String.to_integer(user_id_str)

    case Accounts.block_user(user.id, target_id) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:blocked_ids, MapSet.put(socket.assigns.blocked_ids, target_id))
         |> assign(:popover_user, nil)
         |> put_flash(:info, "User blocked.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not block user.")}
    end
  end

  def handle_event("unblock_user", %{"user-id" => user_id_str}, socket) do
    user = socket.assigns.current_scope.user
    target_id = String.to_integer(user_id_str)

    case Accounts.unblock_user(user.id, target_id) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:blocked_ids, MapSet.delete(socket.assigns.blocked_ids, target_id))
         |> put_flash(:info, "User unblocked.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not unblock user.")}
    end
  end

  ## Deferred Channel Loading (skeleton screens)

  @impl true
  def handle_info(:raid_mode_activated, socket) do
    {:noreply,
     socket
     |> assign(:raid_alert, true)
     |> put_flash(:error, "Raid detected! Raid mode has been activated — new joins are blocked.")}
  end

  def handle_info(:raid_mode_deactivated, socket) do
    {:noreply,
     socket
     |> assign(:raid_alert, false)
     |> put_flash(:info, "Raid mode has been deactivated.")}
  end

  def handle_info({:load_channel_data, server_id, channel_id}, socket) do
    user = socket.assigns.current_scope.user

    socket =
      socket
      |> load_server_and_channel(user, server_id, channel_id)
      |> assign(:channel_loading, false)

    {:noreply, socket}
  end

  ## PubSub / Presence

  @impl true
  def handle_info({:new_message, message}, socket) do
    typing_users = Map.delete(socket.assigns.typing_users, message.user_id)

    # Update reply counts if this is a reply
    reply_counts =
      if message.reply_to_id do
        Map.update(socket.assigns.reply_counts, message.reply_to_id, 1, &(&1 + 1))
      else
        socket.assigns.reply_counts
      end

    # If thread panel is open for the parent, add the new reply
    socket =
      if socket.assigns.thread_parent && message.reply_to_id == socket.assigns.thread_parent.id do
        assign(socket, :thread_messages, socket.assigns.thread_messages ++ [message])
      else
        socket
      end

    # Update unread counts — mark read if current channel, increment otherwise
    current_channel = socket.assigns.channel
    current_user = socket.assigns.current_scope.user

    {unread_counts, mention_counts} =
      if current_channel && message.channel_id == current_channel.id do
        Chat.mark_channel_read(current_user.id, current_channel.id)
        {socket.assigns.unread_counts, socket.assigns.mention_counts}
      else
        unread = Map.update(socket.assigns.unread_counts, message.channel_id, 1, &(&1 + 1))

        mentions =
          if message.content &&
               String.contains?(
                 String.downcase(message.content),
                 "@#{String.downcase(current_user.username || current_user.email)}"
               ) do
            Map.update(socket.assigns.mention_counts, message.channel_id, 1, &(&1 + 1))
          else
            socket.assigns.mention_counts
          end

        {unread, mentions}
      end

    # Push browser notification for messages in other channels or mentions
    is_own_message = message.user_id == current_user.id
    is_other_channel = !current_channel || message.channel_id != current_channel.id

    is_mention =
      message.content &&
        String.contains?(
          String.downcase(message.content),
          "@#{String.downcase(current_user.username || current_user.email)}"
        )

    socket =
      if !is_own_message && (is_other_channel || is_mention) do
        channel_name =
          case Enum.find(socket.assigns.channels, &(&1.id == message.channel_id)) do
            %{name: n} -> n
            _ -> "channel"
          end

        push_event(socket, "browser_notify", %{
          title: "##{channel_name}",
          body:
            "#{message.user.username || message.user.email}: #{message.content || "sent an attachment"}",
          is_mention: is_mention
        })
      else
        socket
      end

    {:noreply,
     socket
     |> assign(:typing_users, typing_users)
     |> assign(:reply_counts, reply_counts)
     |> assign(:unread_counts, unread_counts)
     |> assign(:mention_counts, mention_counts)
     |> stream_insert(:messages, message)}
  end

  def handle_info({:message_updated, message}, socket) do
    {:noreply, stream_insert(socket, :messages, message)}
  end

  def handle_info({:message_deleted, message}, socket) do
    {:noreply, stream_delete(socket, :messages, message)}
  end

  def handle_info({:link_preview_ready, message_id}, socket) do
    case Chat.get_message(message_id) do
      nil -> {:noreply, socket}
      message -> {:noreply, stream_insert(socket, :messages, message)}
    end
  end

  def handle_info({:user_typing, user_id, username}, socket) do
    current_user = socket.assigns.current_scope.user

    if user_id == current_user.id do
      {:noreply, socket}
    else
      typing_users =
        Map.put(socket.assigns.typing_users, user_id, %{
          username: username,
          expires_at: System.monotonic_time(:millisecond) + 3000
        })

      Process.send_after(self(), :clear_stale_typers, 3100)
      {:noreply, assign(socket, :typing_users, typing_users)}
    end
  end

  def handle_info(:clear_stale_typers, socket) do
    now = System.monotonic_time(:millisecond)

    typing_users =
      socket.assigns.typing_users
      |> Enum.reject(fn {_id, %{expires_at: exp}} -> exp <= now end)
      |> Map.new()

    {:noreply, assign(socket, :typing_users, typing_users)}
  end

  # SFU offer (initial or renegotiation)
  def handle_info({:voice_offer, %{user_id: _user_id, sdp: sdp}}, socket) do
    {:noreply, push_event(socket, "sdp_offer", %{sdp: sdp.sdp})}
  end

  # SFU ICE candidate
  def handle_info({:voice_ice_candidate, %{user_id: _user_id, candidate: candidate}}, socket) do
    {:noreply,
     push_event(socket, "ice_candidate", %{
       candidate: %{
         candidate: candidate.candidate,
         sdpMid: candidate.sdp_mid,
         sdpMLineIndex: candidate.sdp_m_line_index
       }
     })}
  end

  # Peer joined (Presence handles the UI indicators)
  def handle_info({:voice_peer_joined, %{user_id: _user_id}}, socket) do
    {:noreply, socket}
  end

  # Peer left
  def handle_info({:voice_peer_left, %{user_id: _user_id}}, socket) do
    {:noreply, socket}
  end

  def handle_info(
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

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    server = socket.assigns.server

    if server do
      topic = "presence:server:#{server.id}"
      online_ids = presence_user_ids(topic)
      user_statuses = presence_statuses(topic)

      server_online_counts =
        Map.put(socket.assigns.server_online_counts, server.id, MapSet.size(online_ids))

      {:noreply,
       socket
       |> assign(:online_user_ids, online_ids)
       |> assign(:user_statuses, user_statuses)
       |> assign(:server_online_counts, server_online_counts)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def terminate(_reason, socket) do
    maybe_leave_voice(socket)
    :ok
  end

  ## Helpers

  defp update_presence_status(socket, status) do
    server = socket.assigns.server

    if server do
      user = socket.assigns.current_scope.user
      topic = "presence:server:#{server.id}"

      Presence.update(self(), topic, to_string(user.id), fn meta ->
        Map.put(meta, :status, status)
      end)
    end
  end

  defp update_voice_presence(socket, voice_state) do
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

  defp maybe_leave_voice(socket) do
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

  defp build_voice_users(voice_channels) do
    Map.new(voice_channels, fn vc ->
      users =
        Presence.list("voice:#{vc.id}")
        |> Enum.map(fn {user_id, %{metas: [meta | _]}} ->
          Map.put(meta, :user_id, String.to_integer(user_id))
        end)

      {vc.id, users}
    end)
  end

  defp rebuild_voice_users_for_channel(voice_users, channel_id) do
    users =
      Presence.list("voice:#{channel_id}")
      |> Enum.map(fn {user_id, %{metas: [meta | _]}} ->
        Map.put(meta, :user_id, String.to_integer(user_id))
      end)

    Map.put(voice_users, channel_id, users)
  end

  defp video_grid_style(count) when count <= 1, do: "grid-template-columns: 1fr;"
  defp video_grid_style(count) when count <= 4, do: "grid-template-columns: repeat(2, 1fr);"
  defp video_grid_style(count) when count <= 9, do: "grid-template-columns: repeat(3, 1fr);"
  defp video_grid_style(_count), do: "grid-template-columns: repeat(4, 1fr);"

  defp presence_user_ids(topic) do
    Presence.list(topic)
    |> Map.keys()
    |> Enum.map(&String.to_integer/1)
    |> MapSet.new()
  end

  defp presence_statuses(topic) do
    Presence.list(topic)
    |> Enum.map(fn {id, %{metas: [meta | _]}} ->
      {String.to_integer(id), Map.get(meta, :status, "online")}
    end)
    |> Map.new()
  end

  defp server_online_counts(servers) do
    Map.new(servers, fn server ->
      count =
        Presence.list("presence:server:#{server.id}")
        |> map_size()

      {server.id, count}
    end)
  end

  def typing_indicator_text(typing_users) do
    names = typing_users |> Map.values() |> Enum.map(& &1.username)

    case names do
      [] -> nil
      [one] -> "#{one} is typing"
      [a, b] -> "#{a} and #{b} are typing"
      [a, b | rest] -> "#{a}, #{b}, and #{length(rest)} more are typing"
    end
  end

  defp has_permission?(nil, _flag), do: false

  defp has_permission?(membership, flag) do
    membership.role && Permissions.has?(membership.role.permissions, flag)
  end

  def server_initial(name) do
    name
    |> String.trim()
    |> String.first()
    |> case do
      nil -> "?"
      char -> String.upcase(char)
    end
  end

  def can_modify_message?(message, user, membership) do
    message.user_id == user.id ||
      has_permission?(membership, Permissions.manage_messages())
  end

  def has_permission_for?(membership, flag) do
    has_permission?(membership, flag)
  end

  def grouped_reactions(reactions) do
    reactions
    |> Enum.group_by(& &1.emoji)
    |> Enum.map(fn {emoji, rxns} ->
      %{emoji: emoji, count: length(rxns), user_ids: Enum.map(rxns, & &1.user_id)}
    end)
    |> Enum.sort_by(& &1.emoji)
  end

  defp highlight_search_match(content, query) when is_binary(content) and is_binary(query) do
    query = String.trim(query)

    if query == "" do
      content
    else
      escaped_query = Regex.escape(query)

      Regex.replace(~r/(#{escaped_query})/iu, content, fn _, match ->
        escaped = match |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

        "<mark class=\"bg-flint-ember/30 text-flint-text rounded px-0.5\">#{escaped}</mark>"
      end)
      |> Phoenix.HTML.raw()
    end
  end

  defp highlight_search_match(content, _query), do: content

  defp parse_date_param(nil), do: nil
  defp parse_date_param(""), do: nil

  defp parse_date_param(date_string) do
    case Date.from_iso8601(date_string) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp upload_error_to_string(:too_large), do: "File is too large (max 8 MB)"
  defp upload_error_to_string(:too_many_files), do: "Only one file per message"
  defp upload_error_to_string(:not_accepted), do: "File type not supported"
  defp upload_error_to_string(err), do: "Upload error: #{inspect(err)}"

  defp check_timeout(server, _user) when is_nil(server), do: :ok

  defp check_timeout(server, user) do
    case Moderation.get_active_timeout(server.id, user.id) do
      nil -> :ok
      timeout -> {:error, :timed_out, timeout}
    end
  end

  defp check_automod(_content, nil), do: :ok

  defp check_automod(content, server) do
    case Moderation.check_automod(content, server.id) do
      {:ok, :pass} -> :ok
      {:blocked, rule} -> {:error, :automod_blocked, rule}
      {:flagged, _rule} -> :ok
    end
  end

  defp format_duration(seconds) when seconds < 60, do: "#{seconds} seconds"
  defp format_duration(seconds) when seconds < 3600, do: "#{div(seconds, 60)} minutes"
  defp format_duration(seconds) when seconds < 86400, do: "#{div(seconds, 3600)} hours"
  defp format_duration(seconds), do: "#{div(seconds, 86400)} days"

  def highlight_mentions(content, members \\ []) do
    member_map =
      members
      |> Enum.reduce(%{}, fn m, acc ->
        username = m.user.username || m.user.email
        color = if(m.role, do: m.role.color, else: "#F5EDE6")
        Map.put(acc, String.downcase(username), %{user_id: m.user.id, color: color})
      end)

    Regex.replace(~r/@(\w+)/, content, fn match, username ->
      escaped = match |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

      case Map.get(member_map, String.downcase(username)) do
        %{user_id: user_id, color: color} ->
          "<a href=\"/profile/#{user_id}\" class=\"rounded px-0.5 no-underline hover:underline\" style=\"background: #{color}33; color: #{color};\">#{escaped}</a>"

        nil ->
          "<span class=\"rounded bg-flint-ember/30 text-flint-ember px-0.5\">#{escaped}</span>"
      end
    end)
    |> Phoenix.HTML.raw()
  end
end
