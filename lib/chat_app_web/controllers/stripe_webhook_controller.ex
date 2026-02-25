defmodule ChatAppWeb.StripeWebhookController do
  @moduledoc """
  Handles incoming Stripe webhook events.

  Configure this endpoint in your Stripe dashboard:
  https://dashboard.stripe.com/webhooks

  Events to enable:
  - account.updated
  - account.application.deauthorized
  """

  use ChatAppWeb, :controller
  require Logger

  alias ChatApp.Billing

  @doc """
  Receives and processes Stripe webhook events.

  The request body must be the raw payload for signature verification.
  """
  def handle(conn, _params) do
    with {:ok, raw_body} <- get_raw_body(conn),
         {:ok, event} <- verify_webhook(raw_body, conn),
         {:ok, _result} <- Billing.handle_webhook_event(event) do
      json(conn, %{status: "ok"})
    else
      {:error, :invalid_signature} ->
        Logger.warning("Stripe webhook signature verification failed")

        conn
        |> put_status(:bad_request)
        |> json(%{error: "Invalid signature"})

      {:error, reason} ->
        Logger.error("Stripe webhook error: #{inspect(reason)}")

        conn
        |> put_status(:bad_request)
        |> json(%{error: "Webhook processing failed"})
    end
  end

  defp get_raw_body(conn) do
    case conn.assigns[:raw_body] do
      nil -> {:error, :no_raw_body}
      body -> {:ok, body}
    end
  end

  defp verify_webhook(raw_body, conn) do
    signature = get_req_header(conn, "stripe-signature") |> List.first()
    signing_secret = Application.get_env(:stripity_stripe, :signing_secret)

    case Stripe.Webhook.construct_event(raw_body, signature, signing_secret) do
      {:ok, event} -> {:ok, event}
      {:error, _} -> {:error, :invalid_signature}
    end
  end
end
