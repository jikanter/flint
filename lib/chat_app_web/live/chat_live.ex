defmodule ChatAppWeb.ChatLive do
  use ChatAppWeb, :live_view

  alias ChatApp.{Accounts, Chat, ContentScanner, Moderation, RateLimiter}
  alias ChatApp.Chat.{Server, Channel, Message, Permissions}
  alias ChatAppWeb.Presence

  # Extracted helpers — import for template use
  import ChatAppWeb.ChatLive.Helpers
  alias ChatAppWeb.ChatLive.VoiceHandlers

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
      # Wave 3: Schema features
      |> assign(:slowmode_cooldowns, %{})
      |> assign(:notification_levels, %{})
      |> assign(:thread_unread_counts, %{})
      # Wave 4: Categories & Theme
      |> assign(:categories, [])
      |> assign(:collapsed_categories, MapSet.new())
      # Wave 2: Keyboard & Navigation
      |> assign(:quick_switcher_open, false)
      |> assign(:quick_switcher_query, "")
      |> assign(:quick_switcher_results, [])
      |> assign(:quick_switcher_selected_index, 0)
      |> assign(:shortcuts_help_open, false)
      |> assign(:context_menu, nil)
      # Developer Platform: Slash commands
      |> assign(:slash_command_suggestions, [])
      |> assign(:show_slash_commands, false)
      |> assign(:server_slash_commands, [])
      # Phase 33 Wave 1: GIF, Status, Nicknames
      |> assign(:gif_picker_open, false)
      |> assign(:gif_results, [])
      |> assign(:gif_query, "")
      |> assign(:status_modal_open, false)
      |> assign(:nickname_modal_open, false)
      |> assign(:nickname_member_id, nil)
      |> assign(:poll_form_open, false)
      # Phase 33 Wave 4: Forums + Events
      |> assign(:forum_posts, [])
      |> assign(:forum_post, nil)
      |> assign(:forum_messages, [])
      |> assign(:events, [])
      |> stream(:messages, [])
      |> allow_upload(:attachment,
        accept: ~w(.jpg .jpeg .png .gif .webp .pdf .txt .zip .tar .gz),
        max_entries: 1,
        max_file_size: ChatApp.FeatureGate.limit(user, :max_file_size)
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
        VoiceHandlers.maybe_leave_voice(socket)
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
      categories = Chat.list_categories(server.id)

      # NSFW gating: if channel is NSFW and not confirmed, show confirmation
      if channel.nsfw && !MapSet.member?(socket.assigns.nsfw_confirmed, channel.id) do
        socket
        |> assign(:server, server)
        |> assign(:channels, channels)
        |> assign(:channel, nil)
        |> assign(:members, Chat.list_members(server.id))
        |> assign(:membership, membership)
        |> assign(:roles, Chat.list_roles(server.id))
        |> assign(:categories, categories)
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

        voice_users = VoiceHandlers.build_voice_users(voice_channels)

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
        |> assign(:categories, categories)
        |> assign(:notification_levels, Chat.notification_levels_for_server(user.id, server.id))
        |> assign(:server_slash_commands, ChatApp.Developers.list_slash_commands(server.id))
        |> assign(:slash_command_suggestions, [])
        |> assign(:show_slash_commands, false)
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
        categories = Chat.list_categories(server.id)

        socket
        |> assign(:server, server)
        |> assign(:channels, channels)
        |> assign(:channel, nil)
        |> assign(:members, members)
        |> assign(:membership, membership)
        |> assign(:roles, roles)
        |> assign(:bans, [])
        |> assign(:custom_emojis, custom_emojis)
        |> assign(:categories, categories)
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

  ## Slash Commands

  def handle_event("select_slash_command", %{"name" => name}, socket) do
    # When user selects a slash command from autocomplete, execute it
    command = Enum.find(socket.assigns.server_slash_commands, &(&1.name == name))

    if command do
      execute_slash_command(command, socket)
    else
      {:noreply, assign(socket, show_slash_commands: false, slash_command_suggestions: [])}
    end
  end

  def handle_event("component_interaction", params, socket) do
    user = socket.assigns.current_scope.user
    message_id = params["message-id"]
    custom_id = params["custom-id"]
    interaction_type = params["type"]
    value = params["value"]

    # Broadcast interaction to bots via PubSub
    message = Chat.get_message(String.to_integer(message_id))

    if message && message.user.bot do
      Phoenix.PubSub.broadcast(ChatApp.PubSub, "interaction:#{message.user_id}", %{
        type: "INTERACTION_CREATE",
        custom_id: custom_id,
        interaction_type: interaction_type,
        value: value,
        user_id: user.id,
        message_id: message.id,
        channel_id: message.channel_id
      })
    end

    {:noreply, socket}
  end

  def handle_event("send_message", %{"message" => message_params}, socket) do
    user = socket.assigns.current_scope.user
    channel = socket.assigns.channel

    # Check for slash command
    content = message_params["content"] || ""

    if String.starts_with?(content, "/") and socket.assigns.server do
      command_name = content |> String.trim_leading("/") |> String.split(" ") |> hd()

      case Enum.find(socket.assigns.server_slash_commands, &(&1.name == command_name)) do
        nil -> :ok
        command -> execute_slash_command(command, socket)
      end
    end

    membership = socket.assigns.membership
    server = socket.assigns.server

    is_moderator =
      membership && Permissions.has?(membership.role.permissions, Permissions.moderate())

    # Check pipeline: verification → timeout → slow mode → rate limit → mention spam → automod
    with :ok <- Chat.can_post_with_membership?(server, user, membership),
         :ok <- check_timeout(server, user),
         :ok <- check_slowmode(channel, user, is_moderator),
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
              {:ok, url} = ChatApp.Uploads.store(path, filename, entry.client_type)

              {:ok,
               %{
                 url: url,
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

            # Push notifications to mobile devices
            ChatApp.Notifications.notify_channel_message(message, channel, user.id)

            {:noreply,
             socket
             |> assign(:replying_to, nil)
             |> assign(:message_form, to_form(Message.changeset(%Message{}, %{})))}

          {:error, changeset} ->
            {:noreply, assign(socket, :message_form, to_form(changeset))}
        end
      end

      # close infected check else
    else
      {:error, :verification_required, msg} ->
        {:noreply, put_flash(socket, :error, msg)}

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

      {:error, :slowmode, remaining} ->
        {:noreply, put_flash(socket, :error, "Slow mode active. Wait #{remaining}s.")}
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

        "appeals" ->
          appeals = Moderation.list_appeals(server.id)
          assign(socket, :appeals, appeals)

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

  ## Appeals

  def handle_event("resolve_appeal", params, socket) do
    membership = socket.assigns.membership

    if membership && Permissions.has?(membership.role.permissions, Permissions.moderate()) do
      user = socket.assigns.current_scope.user
      appeal_id = String.to_integer(params["id"])
      resolution = params["resolution"]

      case Moderation.resolve_appeal(appeal_id, user.id, resolution) do
        {:ok, _} ->
          appeals = Moderation.list_appeals(socket.assigns.server.id)
          bans = Chat.list_bans(socket.assigns.server.id)

          {:noreply,
           socket
           |> assign(:appeals, appeals)
           |> assign(:bans, bans)
           |> put_flash(:info, "Appeal #{resolution}.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not resolve appeal.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You don't have permission to manage appeals.")}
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

  def handle_event("boost_server", _, socket) do
    server = socket.assigns.server
    user = socket.assigns.current_scope.user

    case Chat.boost_server(server, user) do
      {:ok, updated_server} ->
        {:noreply,
         socket
         |> assign(:server, updated_server)
         |> put_flash(:info, "Server boosted!")}

      {:error, :upgrade_required} ->
        {:noreply, put_flash(socket, :error, "Boosting requires a Pro subscription.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "You've already boosted this server.")}
    end
  end

  def handle_event("unboost_server", _, socket) do
    server = socket.assigns.server
    user = socket.assigns.current_scope.user

    case Chat.unboost_server(server, user.id) do
      {:ok, updated_server} ->
        {:noreply,
         socket
         |> assign(:server, updated_server)
         |> put_flash(:info, "Boost removed.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not remove boost.")}
    end
  end

  def handle_event("update_verification_level", %{"level" => level_str}, socket) do
    membership = socket.assigns.membership

    if membership &&
         Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      level = String.to_integer(level_str)

      case Chat.update_server(socket.assigns.server, %{verification_level: level}) do
        {:ok, updated_server} ->
          {:noreply,
           socket
           |> assign(:server, updated_server)
           |> put_flash(:info, "Verification level updated.")}

        {:error, _changeset} ->
          {:noreply, put_flash(socket, :error, "Failed to update verification level.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Insufficient permissions.")}
    end
  end

  def handle_event("set_vanity_slug", %{"slug" => slug}, socket) do
    membership = socket.assigns.membership
    server = socket.assigns.server
    owner = socket.assigns.current_scope.user

    if membership && membership.role.name == "owner" do
      slug = String.trim(slug)

      if slug == "" do
        case Chat.update_server(server, %{vanity_slug: nil}) do
          {:ok, updated_server} ->
            {:noreply,
             socket
             |> assign(:server, updated_server)
             |> put_flash(:info, "Vanity URL removed.")}

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "Failed to remove vanity URL.")}
        end
      else
        case Chat.set_vanity_slug(server, slug, owner) do
          {:ok, updated_server} ->
            {:noreply,
             socket
             |> assign(:server, updated_server)
             |> put_flash(:info, "Vanity URL set to /#{slug}")}

          {:error, :upgrade_required} ->
            {:noreply, put_flash(socket, :error, "Vanity URLs require a Pro subscription.")}

          {:error, changeset} ->
            msg =
              changeset.errors
              |> Enum.map(fn {field, {msg, _}} -> "#{field} #{msg}" end)
              |> Enum.join(", ")

            {:noreply, put_flash(socket, :error, "Failed: #{msg}")}
        end
      end
    else
      {:noreply, put_flash(socket, :error, "Only the server owner can set vanity URLs.")}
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

  def handle_event("ip_ban_member", %{"membership_id" => membership_id}, socket) do
    membership = socket.assigns.membership
    server = socket.assigns.server

    if has_permission?(membership, Permissions.moderate()) do
      target = Enum.find(socket.assigns.members, &(to_string(&1.id) == membership_id))

      if target do
        ip = ChatApp.Accounts.get_user_latest_ip(target.user_id)

        if ip do
          case Chat.create_ip_ban(
                 %{ip_address: ip},
                 server.id,
                 socket.assigns.current_scope.user.id
               ) do
            {:ok, _} ->
              {:noreply, put_flash(socket, :info, "IP #{ip} banned from this server.")}

            {:error, _} ->
              {:noreply, put_flash(socket, :error, "Failed to IP ban (may already be banned).")}
          end
        else
          {:noreply, put_flash(socket, :error, "No IP address found for this user.")}
        end
      else
        {:noreply, put_flash(socket, :error, "Member not found.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Insufficient permissions.")}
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
        key = "emoji/#{server.id}_#{name}_#{entry.client_name}"
        {:ok, url} = ChatApp.Uploads.store(path, key, entry.client_type)
        {:ok, url}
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

  ## Keyboard & Navigation (Wave 2)

  def handle_event("toggle_quick_switcher", _, socket) do
    open = !socket.assigns.quick_switcher_open

    {:noreply,
     socket
     |> assign(:quick_switcher_open, open)
     |> assign(:quick_switcher_query, "")
     |> assign(:quick_switcher_results, [])
     |> assign(:quick_switcher_selected_index, 0)}
  end

  def handle_event("quick_switcher_search", %{"query" => query}, socket) do
    results =
      if String.trim(query) == "" do
        []
      else
        Chat.quick_search(socket.assigns.current_scope.user.id, query)
      end

    {:noreply,
     socket
     |> assign(:quick_switcher_query, query)
     |> assign(:quick_switcher_results, results)
     |> assign(:quick_switcher_selected_index, 0)}
  end

  def handle_event("quick_switcher_navigate", %{"key" => "ArrowDown"}, socket) do
    max = max(length(socket.assigns.quick_switcher_results) - 1, 0)
    idx = min(socket.assigns.quick_switcher_selected_index + 1, max)
    {:noreply, assign(socket, :quick_switcher_selected_index, idx)}
  end

  def handle_event("quick_switcher_navigate", %{"key" => "ArrowUp"}, socket) do
    idx = max(socket.assigns.quick_switcher_selected_index - 1, 0)
    {:noreply, assign(socket, :quick_switcher_selected_index, idx)}
  end

  def handle_event("quick_switcher_navigate", %{"key" => "Enter"}, socket) do
    results = socket.assigns.quick_switcher_results
    idx = socket.assigns.quick_switcher_selected_index

    case Enum.at(results, idx) do
      %{type: "server", id: id} ->
        {:noreply,
         socket
         |> assign(:quick_switcher_open, false)
         |> push_navigate(to: ~p"/chat/servers/#{id}")}

      %{type: "channel", id: id} ->
        # Find the server for this channel
        channel = Chat.get_channel!(id)

        {:noreply,
         socket
         |> assign(:quick_switcher_open, false)
         |> push_navigate(to: ~p"/chat/servers/#{channel.server_id}/channels/#{id}")}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("quick_switcher_navigate", _, socket), do: {:noreply, socket}

  def handle_event("quick_switcher_select", %{"index" => index_str}, socket) do
    idx = String.to_integer(index_str)
    results = socket.assigns.quick_switcher_results

    case Enum.at(results, idx) do
      %{type: "server", id: id} ->
        {:noreply,
         socket
         |> assign(:quick_switcher_open, false)
         |> push_navigate(to: ~p"/chat/servers/#{id}")}

      %{type: "channel", id: id} ->
        channel = Chat.get_channel!(id)

        {:noreply,
         socket
         |> assign(:quick_switcher_open, false)
         |> push_navigate(to: ~p"/chat/servers/#{channel.server_id}/channels/#{id}")}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("escape_pressed", _, socket) do
    cond do
      socket.assigns.quick_switcher_open ->
        {:noreply, assign(socket, :quick_switcher_open, false)}

      socket.assigns.shortcuts_help_open ->
        {:noreply, assign(socket, :shortcuts_help_open, false)}

      socket.assigns.context_menu != nil ->
        {:noreply, assign(socket, :context_menu, nil)}

      socket.assigns.search_open ->
        {:noreply, assign(socket, :search_open, false)}

      socket.assigns.channel ->
        Chat.mark_channel_read(socket.assigns.current_scope.user.id, socket.assigns.channel.id)
        unread_counts = Map.put(socket.assigns.unread_counts, socket.assigns.channel.id, 0)
        mention_counts = Map.put(socket.assigns.mention_counts, socket.assigns.channel.id, 0)

        {:noreply,
         socket
         |> assign(:unread_counts, unread_counts)
         |> assign(:mention_counts, mention_counts)}

      true ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_shortcuts_help", _, socket) do
    {:noreply, assign(socket, :shortcuts_help_open, !socket.assigns.shortcuts_help_open)}
  end

  def handle_event("edit_last_message", _, socket) do
    user = socket.assigns.current_scope.user

    # Find the last message from this user in the current channel
    if socket.assigns.channel do
      case Chat.list_messages(socket.assigns.channel.id, limit: 20) do
        messages when is_list(messages) ->
          last_own = Enum.find(messages, fn m -> m.user_id == user.id end)

          if last_own do
            edit_form = to_form(Message.changeset(last_own, %{}))

            {:noreply,
             socket |> assign(:editing_message_id, last_own.id) |> assign(:edit_form, edit_form)}
          else
            {:noreply, socket}
          end

        _ ->
          {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  # Context menu events
  def handle_event("show_context_menu", %{"type" => type, "id" => id, "x" => x, "y" => y}, socket) do
    {:noreply, assign(socket, :context_menu, %{type: type, id: id, x: x, y: y})}
  end

  def handle_event("close_context_menu", _, socket) do
    {:noreply, assign(socket, :context_menu, nil)}
  end

  def handle_event("mark_server_read", _, socket) do
    if socket.assigns.server do
      user = socket.assigns.current_scope.user
      Chat.mark_server_read(user.id, socket.assigns.server.id)
      # Reset all unread/mention counts for this server
      {:noreply,
       socket
       |> assign(:unread_counts, %{})
       |> assign(:mention_counts, %{})}
    else
      {:noreply, socket}
    end
  end

  ## Wave 3: Slow Mode, Notification Controls, Thread Reads

  def handle_event("set_notification_level", %{"level" => level}, socket) do
    user = socket.assigns.current_scope.user
    channel = socket.assigns.channel

    if channel do
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, level)
      levels = Map.put(socket.assigns.notification_levels, channel.id, level)
      {:noreply, assign(socket, :notification_levels, levels)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("update_slowmode", %{"slowmode" => seconds_str}, socket) do
    seconds = String.to_integer(seconds_str)
    channel = socket.assigns.channel

    if channel && has_permission_for?(socket.assigns.membership, Permissions.manage_channels()) do
      case Chat.update_channel(channel, %{slowmode_seconds: seconds}) do
        {:ok, updated} ->
          {:noreply, assign(socket, :channel, updated)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not update slow mode.")}
      end
    else
      {:noreply, socket}
    end
  end

  ## Category Management

  def handle_event("create_category", %{"name" => name}, socket) do
    server = socket.assigns.server

    if has_permission_for?(socket.assigns.membership, Permissions.manage_channels()) do
      position = length(socket.assigns.categories)

      case Chat.create_category(%{name: name, position: position}, server.id) do
        {:ok, _cat} ->
          categories = Chat.list_categories(server.id)
          {:noreply, assign(socket, :categories, categories)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not create category.")}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("delete_category", %{"id" => id_str}, socket) do
    if has_permission_for?(socket.assigns.membership, Permissions.manage_channels()) do
      category = ChatApp.Repo.get!(ChatApp.Chat.ChannelCategory, String.to_integer(id_str))
      Chat.delete_category(category)
      categories = Chat.list_categories(socket.assigns.server.id)
      channels = Chat.list_channels(socket.assigns.server.id)
      {:noreply, socket |> assign(:categories, categories) |> assign(:channels, channels)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("toggle_category", %{"id" => id_str}, socket) do
    id = String.to_integer(id_str)
    collapsed = socket.assigns.collapsed_categories

    collapsed =
      if MapSet.member?(collapsed, id),
        do: MapSet.delete(collapsed, id),
        else: MapSet.put(collapsed, id)

    {:noreply, assign(socket, :collapsed_categories, collapsed)}
  end

  def handle_event("move_to_category", %{"channel-id" => ch_id, "category-id" => cat_id}, socket) do
    if has_permission_for?(socket.assigns.membership, Permissions.manage_channels()) do
      channel = Chat.get_channel!(ch_id)
      cat_value = if cat_id == "", do: nil, else: String.to_integer(cat_id)
      Chat.update_channel(channel, %{category_id: cat_value})
      channels = Chat.list_channels(socket.assigns.server.id)
      {:noreply, assign(socket, :channels, channels)}
    else
      {:noreply, socket}
    end
  end

  ## Theme Toggle

  def handle_event("toggle_theme", _, socket) do
    user = socket.assigns.current_scope.user
    new_theme = if user.theme == "dark", do: "light", else: "dark"

    case Accounts.update_user_profile(user, %{theme: new_theme}) do
      {:ok, updated_user} ->
        {:noreply,
         socket
         |> assign(:current_scope, %{socket.assigns.current_scope | user: updated_user})
         |> push_event("theme_changed", %{theme: new_theme})}

      {:error, _} ->
        {:noreply, socket}
    end
  end

  ## Forum Channels

  def handle_event("create_forum_post", %{"post" => params}, socket) do
    channel = socket.assigns.channel
    user = socket.assigns.current_scope.user

    case Chat.create_forum_post(params, channel, user) do
      {:ok, _post} ->
        posts = Chat.list_forum_posts(channel.id)
        {:noreply, assign(socket, :forum_posts, posts)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not create post.")}
    end
  end

  def handle_event("open_forum_post", %{"post-id" => post_id}, socket) do
    post = Chat.get_forum_post!(post_id)
    messages = Chat.list_forum_post_messages(post.id)
    {:noreply, assign(socket, forum_post: post, forum_messages: messages)}
  end

  def handle_event("close_forum_post", _, socket) do
    {:noreply, assign(socket, forum_post: nil, forum_messages: [])}
  end

  def handle_event("send_forum_reply", %{"message" => %{"content" => content}}, socket) do
    post = socket.assigns.forum_post
    user = socket.assigns.current_scope.user

    if post do
      case Chat.create_forum_message(%{content: content}, post, user) do
        {:ok, message} ->
          {:noreply, assign(socket, :forum_messages, socket.assigns.forum_messages ++ [message])}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not send reply.")}
      end
    else
      {:noreply, socket}
    end
  end

  ## Events

  def handle_event("create_event", %{"event" => params}, socket) do
    server = socket.assigns.server
    user = socket.assigns.current_scope.user

    case Chat.create_event(params, server, user) do
      {:ok, _event} ->
        events = Chat.list_upcoming_events(server.id)
        {:noreply, assign(socket, :events, events)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not create event.")}
    end
  end

  def handle_event("rsvp_event", %{"event-id" => event_id, "status" => status}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.rsvp_event(String.to_integer(event_id), user.id, status) do
      {:ok, _} ->
        events = Chat.list_upcoming_events(socket.assigns.server.id)
        {:noreply, assign(socket, :events, events)}

      {:error, _} ->
        {:noreply, socket}
    end
  end

  def handle_event("delete_event", %{"event-id" => event_id}, socket) do
    event = Chat.get_event!(event_id)
    Chat.delete_event(event)
    events = Chat.list_upcoming_events(socket.assigns.server.id)
    {:noreply, assign(socket, :events, events)}
  end

  ## Community Onboarding

  def handle_event("accept_rules", _, socket) do
    membership = socket.assigns.membership

    case ChatApp.Chat.Onboarding.accept_rules(membership) do
      {:ok, updated} ->
        {:noreply, assign(socket, :membership, updated)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not accept rules.")}
    end
  end

  def handle_event("complete_onboarding", _, socket) do
    membership = socket.assigns.membership

    case ChatApp.Chat.Onboarding.complete_onboarding(membership) do
      {:ok, updated} ->
        {:noreply, assign(socket, :membership, updated)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not complete onboarding.")}
    end
  end

  ## Polls

  def handle_event("create_poll", %{"poll" => params}, socket) do
    channel = socket.assigns.channel
    user = socket.assigns.current_scope.user

    options =
      params
      |> Map.get("options", %{})
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> Enum.map(fn {_k, v} -> v end)
      |> Enum.reject(&(&1 == ""))

    if length(options) < 2 do
      {:noreply, put_flash(socket, :error, "Poll needs at least 2 options.")}
    else
      # Create a message first, then attach the poll
      case Chat.create_message(%{content: "📊 " <> params["question"]}, channel, user) do
        {:ok, message} ->
          expires_at =
            case params["duration"] do
              "1h" -> DateTime.add(DateTime.utc_now(), 3600, :second)
              "24h" -> DateTime.add(DateTime.utc_now(), 86400, :second)
              "7d" -> DateTime.add(DateTime.utc_now(), 604_800, :second)
              _ -> nil
            end

          Chat.create_poll(
            message,
            %{
              question: params["question"],
              multiple_choice: params["multiple_choice"] == "true",
              expires_at: expires_at
            },
            options
          )

          {:noreply, assign(socket, :poll_form_open, false)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not create poll.")}
      end
    end
  end

  def handle_event("vote_poll", %{"poll-id" => poll_id, "option-id" => option_id}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.vote_on_poll(
           String.to_integer(poll_id),
           String.to_integer(option_id),
           user.id
         ) do
      :ok ->
        {:noreply, socket}

      {:error, :poll_expired} ->
        {:noreply, put_flash(socket, :error, "This poll has ended.")}

      _ ->
        {:noreply, socket}
    end
  end

  ## GIF Picker

  def handle_event("open_gif_picker", _, socket) do
    case ChatApp.GifSearch.trending() do
      {:ok, gifs} ->
        {:noreply, assign(socket, gif_picker_open: true, gif_results: gifs, gif_query: "")}

      _ ->
        {:noreply, assign(socket, gif_picker_open: true, gif_results: [], gif_query: "")}
    end
  end

  def handle_event("close_gif_picker", _, socket) do
    {:noreply, assign(socket, gif_picker_open: false, gif_results: [], gif_query: "")}
  end

  def handle_event("search_gifs", %{"query" => query}, socket) do
    results =
      if String.trim(query) == "" do
        case ChatApp.GifSearch.trending() do
          {:ok, gifs} -> gifs
          _ -> []
        end
      else
        case ChatApp.GifSearch.search(query) do
          {:ok, gifs} -> gifs
          _ -> []
        end
      end

    {:noreply, assign(socket, gif_results: results, gif_query: query)}
  end

  def handle_event("send_gif", %{"url" => gif_url}, socket) do
    channel = socket.assigns.channel
    user = socket.assigns.current_scope.user

    if channel do
      Chat.create_message(%{content: gif_url}, channel, user)
    end

    {:noreply, assign(socket, gif_picker_open: false, gif_results: [], gif_query: "")}
  end

  ## Custom Status

  def handle_event("open_status_modal", _, socket) do
    {:noreply, assign(socket, :status_modal_open, true)}
  end

  def handle_event("close_status_modal", _, socket) do
    {:noreply, assign(socket, :status_modal_open, false)}
  end

  def handle_event("save_status", %{"status" => params}, socket) do
    user = socket.assigns.current_scope.user

    expires_at =
      case params["duration"] do
        "1h" -> DateTime.add(DateTime.utc_now(), 3600, :second)
        "4h" -> DateTime.add(DateTime.utc_now(), 14400, :second)
        "today" -> DateTime.add(DateTime.utc_now(), 86400, :second)
        _ -> nil
      end

    attrs = %{
      status_text: params["text"],
      status_emoji: params["emoji"],
      status_expires_at: expires_at
    }

    case Accounts.update_user_status(user, attrs) do
      {:ok, updated_user} ->
        {:noreply,
         socket
         |> assign(:current_scope, %{socket.assigns.current_scope | user: updated_user})
         |> assign(:status_modal_open, false)
         |> put_flash(:info, "Status updated.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not update status.")}
    end
  end

  def handle_event("clear_status", _, socket) do
    user = socket.assigns.current_scope.user

    case Accounts.update_user_status(user, %{
           status_text: nil,
           status_emoji: nil,
           status_expires_at: nil
         }) do
      {:ok, updated_user} ->
        {:noreply,
         socket
         |> assign(:current_scope, %{socket.assigns.current_scope | user: updated_user})
         |> assign(:status_modal_open, false)}

      {:error, _} ->
        {:noreply, socket}
    end
  end

  ## Nicknames

  def handle_event("open_nickname_modal", %{"member-id" => member_id}, socket) do
    {:noreply,
     assign(socket, nickname_modal_open: true, nickname_member_id: String.to_integer(member_id))}
  end

  def handle_event("close_nickname_modal", _, socket) do
    {:noreply, assign(socket, nickname_modal_open: false, nickname_member_id: nil)}
  end

  def handle_event("save_nickname", %{"nickname" => nickname}, socket) do
    member_id = socket.assigns.nickname_member_id
    membership = Enum.find(socket.assigns.members, &(&1.id == member_id))

    if membership do
      nick = if String.trim(nickname) == "", do: nil, else: String.trim(nickname)

      case Chat.update_membership_nickname(membership, nick) do
        {:ok, _updated} ->
          members = Chat.list_members(socket.assigns.server.id)

          {:noreply,
           socket
           |> assign(:members, members)
           |> assign(:nickname_modal_open, false)
           |> assign(:nickname_member_id, nil)
           |> put_flash(:info, "Nickname updated.")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Could not update nickname.")}
      end
    else
      {:noreply, socket}
    end
  end

  ## Voice Chat Events

  # Voice events — delegated to VoiceHandlers
  def handle_event("join_voice" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("leave_voice" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("toggle_mute" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("toggle_deafen" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_speaking" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_connection_state" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("sdp_answer" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("ice_candidate" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("camera_toggled" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("screen_share_toggled" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("noise_suppression_toggled" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_ping" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_reconnecting" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_reconnected" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

  def handle_event("voice_reconnect_failed" = ev, params, socket),
    do: VoiceHandlers.handle_voice_event(ev, params, socket)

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

  ## Private helpers for handle_event

  defp execute_slash_command(command, socket) do
    user = socket.assigns.current_scope.user
    channel = socket.assigns.channel

    # POST to handler_url with context
    payload =
      Jason.encode!(%{
        command: command.name,
        user_id: user.id,
        channel_id: channel.id,
        server_id: channel.server_id
      })

    Task.start(fn ->
      :httpc.request(
        :post,
        {String.to_charlist(command.handler_url), [{~c"content-type", ~c"application/json"}],
         ~c"application/json", String.to_charlist(payload)},
        [{:timeout, 10_000}],
        []
      )
    end)

    {:noreply,
     socket
     |> assign(:show_slash_commands, false)
     |> assign(:slash_command_suggestions, [])
     |> put_flash(:info, "Command /#{command.name} executed")}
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
     |> stream_insert(:messages, message)
     |> then(fn s ->
       if is_own_message, do: push_event(s, "message_sent", %{}), else: s
     end)}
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

  # Voice info — delegated to VoiceHandlers
  def handle_info({:voice_offer, _} = msg, socket),
    do: VoiceHandlers.handle_voice_info(msg, socket)

  def handle_info({:voice_ice_candidate, _} = msg, socket),
    do: VoiceHandlers.handle_voice_info(msg, socket)

  def handle_info({:voice_peer_joined, _} = msg, socket),
    do: VoiceHandlers.handle_voice_info(msg, socket)

  def handle_info({:voice_peer_left, _} = msg, socket),
    do: VoiceHandlers.handle_voice_info(msg, socket)

  def handle_info(
        %Phoenix.Socket.Broadcast{topic: "voice:" <> _, event: "presence_diff"} = msg,
        socket
      ) do
    VoiceHandlers.handle_voice_info(msg, socket)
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
    VoiceHandlers.maybe_leave_voice(socket)
    :ok
  end

  ## Helpers (non-extracted — presence helpers that need Presence alias)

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

  @doc false
  def channel_sidebar_item(assigns) do
    # Pull needed values from the parent assigns passed through
    parent = assigns.assigns

    assigns =
      assigns
      |> Map.put(:editing_channel_id, parent.editing_channel_id)
      |> Map.put(:edit_channel_form, parent.edit_channel_form)
      |> Map.put(:current_channel, parent.channel)
      |> Map.put(:membership, parent.membership)
      |> Map.put(:unread_counts, parent.unread_counts)
      |> Map.put(:mention_counts, parent.mention_counts)

    ~H"""
    <div :if={@channel.type == "text"} class="group/ch flex items-center rounded text-sm">
      <%= if @editing_channel_id == @channel.id do %>
        <.form
          for={@edit_channel_form}
          phx-submit="save_edit_channel"
          class="flex-1 px-1 py-0.5"
        >
          <.input
            field={@edit_channel_form[:name]}
            type="text"
            autocomplete="off"
            class="!bg-flint-input !border-flint-input !text-flint-text !py-0.5 !text-sm !px-1"
            phx-debounce="0"
            phx-mounted={JS.focus()}
          />
          <div class="flex gap-1 mt-0.5 text-xs text-flint-muted">
            <button type="submit" class="text-flint-ember hover:underline">save</button>
            <button type="button" phx-click="cancel_edit_channel" class="hover:underline">
              cancel
            </button>
          </div>
        </.form>
      <% else %>
        <.link
          navigate={~p"/chat/servers/#{@server.id}/channels/#{@channel.id}"}
          class={"flex-1 flex items-center gap-1.5 px-2 py-1 " <>
          if(@current_channel && @current_channel.id == @channel.id,
            do: "bg-flint-hover text-flint-text",
            else:
              if(Map.get(@unread_counts, @channel.id, 0) > 0,
                do: "text-flint-text font-semibold hover:bg-flint-hover/50",
                else: "text-flint-muted hover:bg-flint-hover/50 hover:text-flint-text"
              )
          )}
        >
          <span class="text-flint-muted">#</span>
          <span class="flex-1 truncate">{@channel.name}</span>
          <span
            :if={@channel.nsfw}
            class="text-[10px] px-1 py-0.5 rounded bg-red-500/20 text-red-400 font-bold leading-none"
          >
            NSFW
          </span>
          <span
            :if={Map.get(@mention_counts, @channel.id, 0) > 0}
            data-badge-type="mention"
            class="ml-auto min-w-[18px] h-[18px] flex items-center justify-center rounded-full bg-red-500 text-white text-xs font-bold px-1"
          >
            {Map.get(@mention_counts, @channel.id, 0)}
          </span>
          <span
            :if={
              Map.get(@mention_counts, @channel.id, 0) == 0 &&
                Map.get(@unread_counts, @channel.id, 0) > 0
            }
            class="ml-auto w-2 h-2 rounded-full bg-white"
          />
        </.link>
        <div
          :if={has_permission_for?(@membership, ChatApp.Chat.Permissions.manage_channels())}
          class="hidden group-hover/ch:flex items-center pr-1 gap-0.5"
        >
          <button
            phx-click="move_channel"
            phx-value-id={@channel.id}
            phx-value-direction="up"
            class="text-flint-muted hover:text-flint-text p-0.5"
            title="Move Up"
          >
            <.icon name="hero-chevron-up" class="size-3" />
          </button>
          <button
            phx-click="move_channel"
            phx-value-id={@channel.id}
            phx-value-direction="down"
            class="text-flint-muted hover:text-flint-text p-0.5"
            title="Move Down"
          >
            <.icon name="hero-chevron-down" class="size-3" />
          </button>
          <button
            phx-click="edit_channel"
            phx-value-id={@channel.id}
            class="text-flint-muted hover:text-flint-text p-0.5"
            title="Edit"
          >
            <.icon name="hero-pencil-square" class="size-3" />
          </button>
          <button
            phx-click={
              JS.push("request_confirm",
                value: %{
                  title: "Delete Channel",
                  message: "Delete ##{@channel.name}? This cannot be undone.",
                  event: "delete_channel",
                  params: %{id: @channel.id},
                  danger: "true"
                }
              )
              |> show("#confirm-modal")
            }
            class="text-flint-muted hover:text-red-400 p-0.5"
            title="Delete"
          >
            <.icon name="hero-trash" class="size-3" />
          </button>
        </div>
      <% end %>
    </div>
    """
  end
end
