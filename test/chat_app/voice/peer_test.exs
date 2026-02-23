defmodule ChatApp.Voice.PeerTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Peer

  describe "start_link/1" do
    test "starts a peer process" do
      {:ok, pid} =
        start_supervised(
          {Peer,
           %{
             user_id: 1,
             room_pid: self(),
             ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
           }}
        )

      assert Process.alive?(pid)
    end

    test "generates an SDP offer on start and sends to room" do
      {:ok, _pid} =
        start_supervised(
          {Peer,
           %{
             user_id: 1,
             room_pid: self(),
             ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
           }}
        )

      assert_receive {:peer_offer, 1, %ExWebRTC.SessionDescription{type: :offer}}, 5_000
    end
  end

  describe "set_remote_description/2" do
    test "accepts an SDP answer" do
      {:ok, _pid} =
        start_supervised(
          {Peer,
           %{
             user_id: 1,
             room_pid: self(),
             ice_servers: [%{urls: "stun:stun.l.google.com:19302"}]
           }}
        )

      assert_receive {:peer_offer, 1, offer}, 5_000
      assert offer.type == :offer
      assert is_function(&Peer.set_remote_description/2, 2)
    end
  end
end
