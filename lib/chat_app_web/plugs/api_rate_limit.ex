defmodule ChatAppWeb.Plugs.ApiRateLimit do
  @moduledoc """
  Rate limits API requests using Hammer.
  120 req/min for reads (GET/HEAD), 30 req/min for writes (POST/PUT/PATCH/DELETE).
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  @read_limit 120
  @write_limit 30
  @window_ms 60_000

  def init(opts), do: opts

  def call(conn, _opts) do
    token_id = get_token_id(conn)
    {limit, bucket} = rate_config(conn.method, token_id)

    case Hammer.check_rate(bucket, @window_ms, limit) do
      {:allow, count} ->
        conn
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", to_string(max(limit - count, 0)))

      {:deny, _limit} ->
        retry_after = div(@window_ms, 1000)

        conn
        |> put_status(429)
        |> put_resp_header("retry-after", to_string(retry_after))
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", "0")
        |> json(%{error: "rate_limited", message: "Too many requests", retry_after: retry_after})
        |> halt()
    end
  end

  defp get_token_id(conn) do
    case conn.assigns[:api_token] do
      %{id: id} when not is_nil(id) -> "token:#{id}"
      _ -> "ip:#{:inet.ntoa(conn.remote_ip) |> to_string()}"
    end
  end

  defp rate_config(method, token_id) when method in ~w(GET HEAD) do
    {@read_limit, "api_read:#{token_id}"}
  end

  defp rate_config(_method, token_id) do
    {@write_limit, "api_write:#{token_id}"}
  end
end
