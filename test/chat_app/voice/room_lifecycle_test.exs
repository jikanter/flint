defmodule ChatApp.Voice.RoomLifecycleTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Room

  describe "process monitoring" do
    test "room removes peer when LiveView process dies" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      # Spawn a fake LiveView process
      liveview_pid =
        spawn(fn ->
          receive do
            :stop -> :ok
          end
        end)

      assert :ok = Room.join(room, 100, liveview_pid)
      # Wait for peer setup
      Process.sleep(500)
      assert Room.peer_count(room) == 1

      # Kill the fake LiveView process
      Process.exit(liveview_pid, :kill)
      # Give the Room time to handle the DOWN message
      Process.sleep(500)

      assert Room.peer_count(room) == 0
    end

    test "room notifies remaining peers when liveview process dies" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      # First peer uses self() so we get notifications
      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      # Second peer uses a spawned process
      liveview_pid =
        spawn(fn ->
          receive do
            :stop -> :ok
          end
        end)

      assert :ok = Room.join(room, 101, liveview_pid)
      assert_receive {:voice_peer_joined, %{user_id: 101}}, 5_000
      assert Room.peer_count(room) == 2

      # Kill the second peer's LiveView
      Process.exit(liveview_pid, :kill)

      # We should get notified that peer 101 left
      assert_receive {:voice_peer_left, %{user_id: 101}}, 5_000
      assert Room.peer_count(room) == 1
    end

    test "room survives when all peers disconnect" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      Room.leave(room, 100)
      assert Room.peer_count(room) == 0

      # Room should still be alive
      assert Process.alive?(room)
    end
  end
end
