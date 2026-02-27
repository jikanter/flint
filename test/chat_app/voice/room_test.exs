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

  describe "multi-peer join" do
    test "multiple peers can join and peer_count reflects all" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, %{user_id: 100}}, 10_000

      Room.join(room, 101, self())
      assert_receive {:voice_offer, %{user_id: 101}}, 10_000

      Room.join(room, 102, self())
      assert_receive {:voice_offer, %{user_id: 102}}, 10_000

      assert Room.peer_count(room) == 3
    end

    test "existing peers are notified when a new peer joins" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, %{user_id: 100}}, 10_000

      Room.join(room, 101, self())
      assert_receive {:voice_peer_joined, %{user_id: 101}}, 5_000
    end

    test "remaining peers are notified when a peer leaves" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      Room.join(room, 101, self())
      assert_receive {:voice_offer, _}, 10_000

      Room.leave(room, 101)
      assert_receive {:voice_peer_left, %{user_id: 101}}, 5_000
    end
  end

  describe "max_peers enforcement" do
    test "respects custom max_peers limit" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1, max_peers: 2}})

      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert :ok = Room.join(room, 101, self())
      assert_receive {:voice_offer, _}, 10_000

      assert {:error, :room_full} = Room.join(room, 102, self())
      assert Room.peer_count(room) == 2
    end

    test "allows join after a peer leaves a full room" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1, max_peers: 1}})

      assert :ok = Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      assert {:error, :room_full} = Room.join(room, 101, self())

      Room.leave(room, 100)
      assert Room.peer_count(room) == 0

      assert :ok = Room.join(room, 101, self())
      assert_receive {:voice_offer, _}, 10_000
      assert Room.peer_count(room) == 1
    end
  end

  describe "peer lifecycle (rejoin)" do
    test "peer can leave and rejoin" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000
      assert Room.peer_count(room) == 1

      Room.leave(room, 100)
      assert Room.peer_count(room) == 0

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000
      assert Room.peer_count(room) == 1
    end

    test "leave of non-existent peer is safe" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})
      assert :ok = Room.leave(room, 999)
      assert Room.peer_count(room) == 0
    end
  end

  describe "select_layer/2 (simulcast)" do
    test "active speaker gets high layer" do
      assert Room.select_layer(:active_speaker, 2) == "h"
      assert Room.select_layer(:active_speaker, 25) == "h"
    end

    test "visible peer gets medium layer for small rooms" do
      assert Room.select_layer(:visible, 2) == "m"
      assert Room.select_layer(:visible, 9) == "m"
    end

    test "visible peer gets low layer for large rooms" do
      assert Room.select_layer(:visible, 10) == "l"
      assert Room.select_layer(:visible, 25) == "l"
    end

    test "hidden peer gets nil (no forwarding)" do
      assert Room.select_layer(:hidden, 5) == nil
    end
  end

  describe "active speaker" do
    test "set_active_speaker/2 updates active speaker" do
      {:ok, room} = start_supervised({Room, %{channel_id: 1}})

      Room.join(room, 100, self())
      assert_receive {:voice_offer, _}, 10_000

      # Should not crash
      Room.set_active_speaker(room, 100)
      assert Room.peer_count(room) == 1
    end
  end
end
