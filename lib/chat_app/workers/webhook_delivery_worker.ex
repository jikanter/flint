defmodule ChatApp.Workers.WebhookDeliveryWorker do
  use Oban.Worker, queue: :webhooks, max_attempts: 5

  alias ChatApp.Repo
  alias ChatApp.Developers.Webhook

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"webhook_id" => webhook_id, "event" => event, "payload" => payload}
      }) do
    case Repo.get(Webhook, webhook_id) do
      nil ->
        :ok

      %Webhook{active: false} ->
        :ok

      webhook ->
        body = Jason.encode!(%{event: event, data: payload, timestamp: DateTime.utc_now()})
        signature = compute_signature(webhook.secret, body)

        headers = [
          {"content-type", "application/json"},
          {"x-flint-signature", "sha256=#{signature}"},
          {"x-flint-event", event},
          {"user-agent", "Flint-Webhooks/1.0"}
        ]

        case :httpc.request(
               :post,
               {String.to_charlist(webhook.url),
                Enum.map(headers, fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end),
                ~c"application/json", String.to_charlist(body)},
               [{:timeout, 10_000}, {:connect_timeout, 5_000}],
               []
             ) do
          {:ok, {{_, status, _}, _headers, _body}} when status in 200..299 ->
            :ok

          {:ok, {{_, status, _}, _headers, _body}} ->
            {:error, "HTTP #{status}"}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp compute_signature(secret, body) do
    :crypto.mac(:hmac, :sha256, secret, body)
    |> Base.encode16(case: :lower)
  end
end
