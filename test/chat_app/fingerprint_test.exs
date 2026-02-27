defmodule ChatApp.FingerprintTest do
  use ChatApp.DataCase

  alias ChatApp.Fingerprint

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  describe "store_fingerprint/2" do
    test "stores fingerprint hash on user" do
      user = user_fixture()
      {:ok, updated} = Fingerprint.store_fingerprint(user, "abc123hash")
      assert updated.fingerprint_hash == "abc123hash"
    end
  end

  describe "matches_banned_user?/2" do
    test "returns true when fingerprint matches a banned user" do
      {server, owner} = server_fixture()
      victim = user_fixture()
      ChatApp.Chat.create_membership(server, victim)
      Fingerprint.store_fingerprint(victim, "banned-fingerprint")
      ChatApp.Chat.ban_member(server, victim.id, owner.id, "evasion test")

      assert Fingerprint.matches_banned_user?("banned-fingerprint", server.id)
    end

    test "returns false when fingerprint does not match any banned user" do
      {server, _owner} = server_fixture()
      refute Fingerprint.matches_banned_user?("unknown-fingerprint", server.id)
    end

    test "returns false for nil fingerprint" do
      {server, _owner} = server_fixture()
      refute Fingerprint.matches_banned_user?(nil, server.id)
    end
  end
end
