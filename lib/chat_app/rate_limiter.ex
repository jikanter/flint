defmodule ChatApp.RateLimiter do
  @moduledoc """
  Rate limiting for messages using Hammer (ETS backend).
  """

  @message_limit 5
  @message_window_ms 5_000

  @doc "Check if a user can send a message in a channel. Returns :ok or {:error, :rate_limited}."
  def check_message_rate(user_id, channel_id) do
    key = "msg:#{user_id}:#{channel_id}"

    case Hammer.check_rate(key, @message_window_ms, @message_limit) do
      {:allow, _count} -> :ok
      {:deny, _limit} -> {:error, :rate_limited}
    end
  end
end
