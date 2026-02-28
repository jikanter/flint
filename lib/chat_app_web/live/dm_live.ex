defmodule ChatAppWeb.DmLive do
  use ChatAppWeb, :live_view

  alias ChatApp.{Accounts, ContentScanner, DirectMessages, RateLimiter}
  alias ChatApp.Chat.Message
  alias ChatAppWeb.Presence

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    conversations = DirectMessages.list_conversations_for_user(user.id)

    # Track presence on global DM topic
    dm_presence_topic = "presence:dm"
    Phoenix.PubSub.subscribe(ChatApp.PubSub, dm_presence_topic)

    if connected?(socket) do
      Presence.track(self(), dm_presence_topic, to_string(user.id), %{
        username: user.username || user.email
      })
    end

    online_user_ids = dm_presence_user_ids(dm_presence_topic)

    socket =
      socket
      |> assign(:conversations, conversations)
      |> assign(:conversation, nil)
      |> assign(:other_user, nil)
      |> assign(:online_user_ids, online_user_ids)
      |> assign(:message_form, to_form(Message.changeset(%Message{}, %{})))
      |> assign(:search_query, "")
      |> assign(:search_results, [])
      |> assign(:typing_users, %{})
      |> assign(:mobile_sidebar_open, false)
      |> stream(:messages, [])
      |> allow_upload(:attachment,
        accept: ~w(.jpg .jpeg .png .gif .webp .pdf .txt .zip .tar .gz),
        max_entries: 1,
        max_file_size: 8_000_000
      )

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    user = socket.assigns.current_scope.user
    old_conversation = socket.assigns.conversation

    # Unsubscribe from old conversation
    if old_conversation do
      Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "dm:#{old_conversation.id}")
    end

    socket =
      case params do
        %{"conversation_id" => conversation_id} ->
          load_conversation(socket, user, conversation_id)

        _ ->
          socket
          |> assign(:conversation, nil)
          |> assign(:other_user, nil)
          |> assign(:typing_users, %{})
          |> stream(:messages, [], reset: true)
      end

    # Auto-close mobile drawer on navigation
    socket = assign(socket, :mobile_sidebar_open, false)

    {:noreply, socket}
  end

  defp load_conversation(socket, user, conversation_id) do
    conversation = DirectMessages.get_conversation!(conversation_id)

    if DirectMessages.member?(user.id, conversation.id) do
      messages = DirectMessages.list_messages(conversation.id)
      other = DirectMessages.other_user(conversation, user.id)

      Phoenix.PubSub.subscribe(ChatApp.PubSub, "dm:#{conversation.id}")

      socket
      |> assign(:conversation, conversation)
      |> assign(:other_user, other)
      |> assign(:typing_users, %{})
      |> stream(:messages, messages, reset: true)
    else
      socket
      |> put_flash(:error, "You are not a member of this conversation.")
      |> push_navigate(to: ~p"/dm")
    end
  end

  ## Mobile Drawer Events

  @impl true
  def handle_event("toggle_mobile_sidebar", _, socket) do
    {:noreply, assign(socket, :mobile_sidebar_open, !socket.assigns.mobile_sidebar_open)}
  end

  def handle_event("close_mobile_sidebar", _, socket) do
    {:noreply, assign(socket, :mobile_sidebar_open, false)}
  end

  ## Events

  def handle_event("send_message", %{"message" => message_params}, socket) do
    user = socket.assigns.current_scope.user
    conversation = socket.assigns.conversation

    with :ok <- RateLimiter.check_message_rate(user.id, "dm:#{conversation.id}") do
      # Consume uploaded files
      uploaded_files =
        consume_uploaded_entries(socket, :attachment, fn %{path: path}, entry ->
          file_binary = File.read!(path)

          case ContentScanner.scan(file_binary) do
            {:error, :infected, _threat} ->
              {:ok, :infected}

            _ ->
              uploads_dir = Path.join([:code.priv_dir(:chat_app), "static", "uploads"])
              File.mkdir_p!(uploads_dir)

              filename = "#{System.unique_integer([:positive])}-#{entry.client_name}"
              dest = Path.join(uploads_dir, filename)
              File.cp!(path, dest)

              {:ok,
               %{
                 url: ~p"/uploads/#{filename}",
                 filename: entry.client_name,
                 content_type: entry.client_type
               }}
          end
        end)

      if Enum.any?(uploaded_files, &(&1 == :infected)) do
        {:noreply, put_flash(socket, :error, "File rejected: malware detected.")}
      else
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

        case DirectMessages.create_message(message_params, conversation, user) do
          {:ok, message} ->
            Phoenix.PubSub.broadcast(
              ChatApp.PubSub,
              "dm:#{conversation.id}",
              {:new_message, message}
            )

            # Push notifications to mobile devices
            ChatApp.Notifications.notify_dm_message(message, conversation, user.id)

            # Refresh conversation list (updated_at changed)
            conversations = DirectMessages.list_conversations_for_user(user.id)

            {:noreply,
             socket
             |> assign(:conversations, conversations)
             |> assign(:message_form, to_form(Message.changeset(%Message{}, %{})))
             |> push_event("clear_input", %{})}

          {:error, :blocked} ->
            {:noreply, put_flash(socket, :error, "Cannot send messages to this user.")}

          {:error, changeset} ->
            {:noreply, assign(socket, :message_form, to_form(changeset))}
        end
      end
    else
      {:error, :rate_limited} ->
        {:noreply, put_flash(socket, :error, "You're sending messages too fast. Slow down.")}
    end
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :attachment, ref)}
  end

  def handle_event("typing", _, socket) do
    user = socket.assigns.current_scope.user
    conversation = socket.assigns.conversation

    if conversation do
      Phoenix.PubSub.broadcast(
        ChatApp.PubSub,
        "dm:#{conversation.id}",
        {:user_typing, user.id, user.username || user.email}
      )
    end

    {:noreply, socket}
  end

  def handle_event("search_users", %{"query" => query}, socket) do
    user = socket.assigns.current_scope.user

    results =
      if String.length(query) >= 2 do
        Accounts.search_users(query, user.id)
      else
        []
      end

    {:noreply, assign(socket, search_query: query, search_results: results)}
  end

  def handle_event("start_dm", %{"user-id" => other_user_id}, socket) do
    user = socket.assigns.current_scope.user

    case DirectMessages.find_or_create_dm(user.id, String.to_integer(other_user_id)) do
      {:ok, conversation} ->
        {:noreply,
         socket
         |> assign(:search_query, "")
         |> assign(:search_results, [])
         |> push_navigate(to: ~p"/dm/#{conversation.id}")}

      {:error, :blocked} ->
        {:noreply, put_flash(socket, :error, "Cannot message this user.")}

      {:error, :dm_policy_denied} ->
        {:noreply, put_flash(socket, :error, "This user's privacy settings prevent DMs.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not start conversation.")}
    end
  end

  def handle_event("close_search", _, socket) do
    {:noreply, assign(socket, search_query: "", search_results: [])}
  end

  ## PubSub

  @impl true
  def handle_info({:new_message, message}, socket) do
    typing_users = Map.delete(socket.assigns.typing_users, message.user_id)

    # Refresh conversation list
    user = socket.assigns.current_scope.user
    conversations = DirectMessages.list_conversations_for_user(user.id)

    # Push browser notification for DM messages from other users
    socket =
      if message.user_id != user.id do
        sender_name = message.user.username || message.user.email

        push_event(socket, "browser_notify", %{
          title: "DM from #{sender_name}",
          body: message.content || "sent an attachment",
          is_mention: true
        })
      else
        socket
      end

    {:noreply,
     socket
     |> assign(:typing_users, typing_users)
     |> assign(:conversations, conversations)
     |> stream_insert(:messages, message)
     |> then(fn s ->
       if message.user_id == user.id, do: push_event(s, "message_sent", %{}), else: s
     end)}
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

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    online_user_ids = dm_presence_user_ids("presence:dm")
    {:noreply, assign(socket, :online_user_ids, online_user_ids)}
  end

  ## Helpers

  defp dm_presence_user_ids(topic) do
    Presence.list(topic)
    |> Map.keys()
    |> Enum.map(&String.to_integer/1)
    |> MapSet.new()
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

  def user_initial(name) do
    name
    |> String.trim()
    |> String.first()
    |> case do
      nil -> "?"
      char -> String.upcase(char)
    end
  end

  defp upload_error_to_string(:too_large), do: "File is too large (max 8 MB)"
  defp upload_error_to_string(:too_many_files), do: "Only one file per message"
  defp upload_error_to_string(:not_accepted), do: "File type not supported"
  defp upload_error_to_string(err), do: "Upload error: #{inspect(err)}"
end
