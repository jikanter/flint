defmodule ChatApp.Notifications do
  @moduledoc """
  Context for managing push notification device tokens and dispatching
  push notifications to mobile clients via APNs (iOS) and FCM (Android).
  """

  require Logger

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Notifications.DeviceToken
  alias ChatApp.Notifications.WebPushSubscription

  @doc """
  Registers a device token for push notifications.
  If a token with the same `device_id` already exists for the user,
  it will be updated with the new token value.
  """
  def register_device(user_id, token, platform, device_id \\ nil) do
    attrs = %{
      user_id: user_id,
      token: token,
      platform: platform,
      device_id: device_id,
      last_seen_at: DateTime.utc_now()
    }

    %DeviceToken{}
    |> DeviceToken.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:token, :last_seen_at, :updated_at]},
      conflict_target: [:token]
    )
  end

  @doc """
  Removes a device token, typically called on logout.
  """
  def unregister_device(token) when is_binary(token) do
    {count, _} = Repo.delete_all(from dt in DeviceToken, where: dt.token == ^token)
    {:ok, count}
  end

  @doc """
  Returns all device tokens for a given user.
  """
  def list_device_tokens(user_id) do
    Repo.all(from dt in DeviceToken, where: dt.user_id == ^user_id)
  end

  @doc """
  Returns all device tokens for a list of user IDs.
  """
  def list_device_tokens_for_users(user_ids) when is_list(user_ids) do
    Repo.all(from dt in DeviceToken, where: dt.user_id in ^user_ids)
  end

  @doc """
  Sends a push notification to all registered devices for a user.

  The notification map should contain:
    - `:title` — notification title
    - `:body` — notification body text
    - `:data` — map of key-value data for deep linking (optional)
  """
  def send_push(user_id, %{title: _title, body: _body} = notification) do
    tokens = list_device_tokens(user_id)

    Enum.each(tokens, fn token ->
      dispatch_to_token(token, notification)
    end)

    {:ok, length(tokens)}
  end

  @doc """
  Sends push notifications for a new channel message.
  Dispatches async via TaskSupervisor (best-effort, non-blocking).

  - Fetches all server members
  - Excludes the sender
  - Sends push to each member who has device tokens
  """
  def notify_channel_message(message, channel, sender_id) do
    if not ChatApp.Push.enabled?() do
      {:ok, :push_disabled}
    else
      Task.Supervisor.start_child(ChatApp.TaskSupervisor, fn ->
        server_id = channel.server_id

        member_user_ids =
          from(m in ChatApp.Chat.Membership,
            where: m.server_id == ^server_id and m.user_id != ^sender_id,
            select: m.user_id
          )
          |> Repo.all()

        tokens = list_device_tokens_for_users(member_user_ids)

        notification = %{
          title: "#{message_author_name(message)} in ##{channel.name}",
          body: truncate_body(message.content),
          data: %{
            type: "channel_message",
            deep_link: "flint://chat/servers/#{server_id}/channels/#{channel.id}",
            channel_id: to_string(channel.id),
            server_id: to_string(server_id),
            message_id: to_string(message.id)
          }
        }

        Enum.each(tokens, &dispatch_to_token(&1, notification))
      end)
    end
  end

  @doc """
  Sends push notifications for a new direct message.
  Dispatches async via TaskSupervisor (best-effort, non-blocking).

  - Fetches conversation members
  - Excludes the sender
  - Sends push to each member who has device tokens
  """
  def notify_dm_message(message, conversation, sender_id) do
    if not ChatApp.Push.enabled?() do
      {:ok, :push_disabled}
    else
      Task.Supervisor.start_child(ChatApp.TaskSupervisor, fn ->
        member_user_ids =
          from(cm in ChatApp.Chat.ConversationMember,
            where: cm.conversation_id == ^conversation.id and cm.user_id != ^sender_id,
            select: cm.user_id
          )
          |> Repo.all()

        tokens = list_device_tokens_for_users(member_user_ids)

        notification = %{
          title: message_author_name(message),
          body: truncate_body(message.content),
          data: %{
            type: "dm_message",
            deep_link: "flint://dm/#{conversation.id}",
            conversation_id: to_string(conversation.id),
            message_id: to_string(message.id)
          }
        }

        Enum.each(tokens, &dispatch_to_token(&1, notification))
      end)
    end
  end

  defp dispatch_to_token(%DeviceToken{platform: "apns", token: token}, notification) do
    if ChatApp.Push.enabled?() do
      n =
        Pigeon.APNS.Notification.new(token, "chat.getflint.mobile")
        |> Pigeon.APNS.Notification.put_alert(%{
          "title" => notification.title,
          "body" => notification.body
        })
        |> Pigeon.APNS.Notification.put_custom(%{"data" => notification[:data] || %{}})

      case ChatApp.Push.APNS.push(n) do
        %{response: :success} ->
          :ok

        %{response: reason} when reason in [:bad_device_token, :unregistered] ->
          Logger.info("Removing stale APNs token: #{reason}")
          unregister_device(token)

        %{response: reason} ->
          Logger.warning("APNs push failed: #{inspect(reason)}")
      end
    end

    :ok
  end

  defp dispatch_to_token(%DeviceToken{platform: "fcm", token: token}, notification) do
    if ChatApp.Push.enabled?() do
      data = Map.new(notification[:data] || %{}, fn {k, v} -> {to_string(k), to_string(v)} end)

      n =
        Pigeon.FCM.Notification.new(
          {:token, token},
          %{"title" => notification.title, "body" => notification.body},
          data
        )

      case ChatApp.Push.FCM.push(n) do
        %{response: :success} ->
          :ok

        %{response: :unregistered} ->
          Logger.info("Removing stale FCM token: unregistered")
          unregister_device(token)

        %{response: reason} ->
          Logger.warning("FCM push failed: #{inspect(reason)}")
      end
    end

    :ok
  end

  defp dispatch_to_token(_token, _notification), do: :ok

  defp message_author_name(%{user: %{display_name: name}}) when is_binary(name), do: name
  defp message_author_name(%{user: %{email: email}}), do: email |> String.split("@") |> hd()
  defp message_author_name(_), do: "Someone"

  defp truncate_body(nil), do: ""

  defp truncate_body(content) when byte_size(content) > 100,
    do: String.slice(content, 0, 97) <> "..."

  defp truncate_body(content), do: content

  @doc """
  Cleans up stale device tokens that haven't been seen in 90 days.
  """
  def cleanup_stale_tokens do
    cutoff = DateTime.add(DateTime.utc_now(), -90, :day)

    {count, _} =
      Repo.delete_all(
        from dt in DeviceToken,
          where: dt.last_seen_at < ^cutoff
      )

    {:ok, count}
  end

  ## Web Push Subscriptions

  @doc """
  Registers a web push subscription for a user.
  Updates the existing subscription if the endpoint already exists.
  """
  def register_web_push(user_id, attrs) do
    attrs = Map.put(attrs, :user_id, user_id)

    %WebPushSubscription{}
    |> WebPushSubscription.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:p256dh, :auth, :user_agent, :updated_at]},
      conflict_target: [:endpoint]
    )
  end

  @doc """
  Lists all web push subscriptions for a user.
  """
  def list_web_push_subscriptions(user_id) do
    Repo.all(from s in WebPushSubscription, where: s.user_id == ^user_id)
  end

  @doc """
  Gets a single web push subscription by ID.
  """
  def get_web_push_subscription(id) do
    Repo.get(WebPushSubscription, id)
  end

  @doc """
  Deletes a web push subscription (used when endpoint returns 404/410).
  """
  def delete_web_push_subscription(%WebPushSubscription{} = sub) do
    Repo.delete(sub)
  end

  @doc """
  Unregisters a web push subscription by endpoint URL.
  """
  def unregister_web_push(endpoint) when is_binary(endpoint) do
    {count, _} =
      Repo.delete_all(from s in WebPushSubscription, where: s.endpoint == ^endpoint)

    {:ok, count}
  end

  @doc """
  Sends a web push notification to all of a user's subscriptions via Oban.
  """
  def send_web_push(user_id, payload) when is_map(payload) do
    subscriptions = list_web_push_subscriptions(user_id)

    for sub <- subscriptions do
      ChatApp.Workers.WebPushWorker.new(%{
        subscription_id: sub.id,
        payload: payload
      })
      |> Oban.insert()
    end

    {:ok, length(subscriptions)}
  end
end
