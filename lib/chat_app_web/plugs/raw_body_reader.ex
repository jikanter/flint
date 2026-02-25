defmodule ChatAppWeb.Plugs.RawBodyReader do
  @moduledoc """
  A plug that caches the raw request body for webhook signature verification.

  This is necessary for Stripe webhooks which require the raw body to verify
  the signature.
  """

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case Plug.Conn.read_body(conn) do
      {:ok, body, conn} ->
        Plug.Conn.assign(conn, :raw_body, body)

      {:more, _partial, conn} ->
        # For large bodies, we'd need to accumulate
        # For webhooks, this shouldn't happen
        conn

      {:error, _reason} ->
        conn
    end
  end
end
