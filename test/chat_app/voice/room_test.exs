defmodule ChatApp.Voice.RoomTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Room

  describe "start_link/1" do
    test "starts a room for a channel" do
      {:ok, pid} = start_supervised({Room, %{channel_id: 1}})
      assert Process.alive?(pid)
    end
  end

  describe "join/3" do
    test "adds a peer and returns :ok with offer" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      liveview_pid = self()

      assert :ok = Room.join(room, 100, liveview_pid)

      assert_receive {:voice_offer,
                      %{user_id: 100, sdp: %ExWebRTC.SessionDescription{type: :offer}}},
                     10_000
    end

    test "rejects join when room is full" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1, max_peers: 1}})

      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert {:error, :room_full} = Room.join(room, 101, self())
    end
  end

  describe "leave/2" do
    test "removes a peer from the room" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert :ok = Room.leave(room, 100)
    end
  end

  describe "peer_count/1" do
    test "returns the number of connected peers" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      assert Room.peer_count(room) == 0

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000
      assert Room.peer_count(room) == 1
    end
  end
end
