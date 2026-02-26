defmodule ChatApp.Moderation.RaidDetectorTest do
  use ExUnit.Case, async: false

  alias ChatApp.Moderation.RaidDetector

  # The RaidDetector is started by the application supervision tree,
  # so we can use it directly.

  setup do
    # Use a unique server_id per test to avoid cross-test pollution
    server_id = System.unique_integer([:positive])
    on_exit(fn -> RaidDetector.reset(server_id) end)
    %{server_id: server_id}
  end

  describe "record_join/1" do
    test "returns false when under threshold", %{server_id: server_id} do
      for _ <- 1..9 do
        refute RaidDetector.record_join(server_id)
      end
    end

    test "returns true when threshold hit (10 joins)", %{server_id: server_id} do
      for _ <- 1..9 do
        RaidDetector.record_join(server_id)
      end

      assert RaidDetector.record_join(server_id) == true
    end

    test "continues returning true after threshold", %{server_id: server_id} do
      for _ <- 1..10 do
        RaidDetector.record_join(server_id)
      end

      assert RaidDetector.record_join(server_id) == true
    end
  end

  describe "join_count/1" do
    test "returns 0 for unknown server", %{server_id: server_id} do
      assert RaidDetector.join_count(server_id) == 0
    end

    test "returns accurate count", %{server_id: server_id} do
      for _ <- 1..5 do
        RaidDetector.record_join(server_id)
      end

      assert RaidDetector.join_count(server_id) == 5
    end
  end

  describe "reset/1" do
    test "clears join history", %{server_id: server_id} do
      for _ <- 1..5 do
        RaidDetector.record_join(server_id)
      end

      RaidDetector.reset(server_id)
      # Give the cast time to process
      Process.sleep(10)
      assert RaidDetector.join_count(server_id) == 0
    end
  end
end
