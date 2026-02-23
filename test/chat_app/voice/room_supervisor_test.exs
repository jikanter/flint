defmodule ChatApp.Voice.RoomSupervisorTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.RoomSupervisor

  describe "get_or_start_room/1" do
    test "starts a new room for a channel" do
      {:ok, room_pid} = RoomSupervisor.get_or_start_room(System.unique_integer([:positive]))
      assert Process.alive?(room_pid)
    end

    test "returns existing room on second call" do
      channel_id = System.unique_integer([:positive])
      {:ok, room1} = RoomSupervisor.get_or_start_room(channel_id)
      {:ok, room2} = RoomSupervisor.get_or_start_room(channel_id)
      assert room1 == room2
    end
  end

  describe "stop_room/1" do
    test "stops a running room" do
      channel_id = System.unique_integer([:positive])
      {:ok, room_pid} = RoomSupervisor.get_or_start_room(channel_id)
      assert :ok = RoomSupervisor.stop_room(channel_id)

      ref = Process.monitor(room_pid)
      assert_receive {:DOWN, ^ref, :process, ^room_pid, _}, 1_000
    end
  end
end
