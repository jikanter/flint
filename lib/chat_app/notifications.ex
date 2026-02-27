defmodule ChatApp.Notifications do
  @moduledoc """
  Context for managing push notification device tokens and dispatching
  push notifications to mobile clients via APNs (iOS) and FCM (Android).
  """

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

  # Push dispatch is a stub until Pigeon is added to dependencies.
  # Once pigeon ~> 2.0 is in mix.exs, implement APNs/FCM adapters here.
  defp dispatch_to_token(%DeviceToken{platform: "apns", token: _token}, _notification) do
    # TODO: Pigeon.APNS integration
    # Pigeon.APNS.Notification.new(token, "chat.getflint.mobile")
    # |> Pigeon.APNS.Notification.put_alert(%{"title" => title, "body" => body})
    # |> Pigeon.APNS.push()
    :ok
  end

  defp dispatch_to_token(%DeviceToken{platform: "fcm", token: _token}, _notification) do
    # TODO: Pigeon.FCM integration
    # %Pigeon.FCM.Notification{target: {:token, token}}
    # |> Pigeon.FCM.push()
    :ok
  end

  defp dispatch_to_token(_token, _notification), do: :ok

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
