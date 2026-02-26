defmodule ChatApp.RateLimiterTest do
  use ExUnit.Case, async: false

  alias ChatApp.RateLimiter

  setup do
    # Use unique user/channel IDs to avoid cross-test interference
    user_id = System.unique_integer([:positive])
    channel_id = System.unique_integer([:positive])
    %{user_id: user_id, channel_id: channel_id}
  end

  test "allows up to 5 messages in window", %{user_id: user_id, channel_id: channel_id} do
    for _ <- 1..5 do
      assert :ok = RateLimiter.check_message_rate(user_id, channel_id)
    end
  end

  test "denies 6th message in window", %{user_id: user_id, channel_id: channel_id} do
    for _ <- 1..5 do
      assert :ok = RateLimiter.check_message_rate(user_id, channel_id)
    end

    assert {:error, :rate_limited} = RateLimiter.check_message_rate(user_id, channel_id)
  end

  test "different channels have separate limits", %{user_id: user_id} do
    ch1 = System.unique_integer([:positive])
    ch2 = System.unique_integer([:positive])

    for _ <- 1..5 do
      assert :ok = RateLimiter.check_message_rate(user_id, ch1)
    end

    # Should still be allowed on different channel
    assert :ok = RateLimiter.check_message_rate(user_id, ch2)
  end
end
