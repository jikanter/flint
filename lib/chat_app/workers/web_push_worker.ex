defmodule ChatApp.Workers.WebPushWorker do
  @moduledoc """
  Oban worker for sending web push notifications.
  Automatically removes stale subscriptions on 404/410 responses.
  """
  use Oban.Worker, queue: :notifications, max_attempts: 3

  alias ChatApp.Notifications
  alias ChatApp.WebPush

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_id" => sub_id, "payload" => payload}}) do
    case Notifications.get_web_push_subscription(sub_id) do
      nil ->
        :ok

      subscription ->
        case WebPush.send_notification(subscription, payload) do
          :ok ->
            :ok

          {:error, :gone} ->
            Notifications.delete_web_push_subscription(subscription)
            :ok

          {:error, :not_configured} ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end
    end
  end
end
