defmodule ChatApp.Moderation.TimeoutTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Moderation, Chat, Accounts}

  setup do
    {:ok, mod} = Accounts.register_user(%{email: "mod@test.com", username: "moderator"})
    {:ok, target} = Accounts.register_user(%{email: "target@test.com", username: "target_user"})
    {:ok, server} = Chat.create_server(%{"name" => "Test Server"}, mod)
    %{mod: mod, target: target, server: server}
  end

  describe "timeout_user/5" do
    test "creates a timeout", %{server: server, mod: mod, target: target} do
      assert {:ok, timeout} = Moderation.timeout_user(server.id, target.id, mod.id, "5m")
      assert timeout.user_id == target.id
      assert timeout.server_id == server.id
      assert timeout.moderator_id == mod.id
      assert DateTime.compare(timeout.expires_at, DateTime.utc_now()) == :gt
    end

    test "replaces existing timeout", %{server: server, mod: mod, target: target} do
      {:ok, _} = Moderation.timeout_user(server.id, target.id, mod.id, "5m")
      {:ok, timeout2} = Moderation.timeout_user(server.id, target.id, mod.id, "1h")
      # Should have a later expiration
      assert DateTime.diff(timeout2.expires_at, DateTime.utc_now(), :second) > 300
    end

    test "creates audit log entry", %{server: server, mod: mod, target: target} do
      {:ok, _} = Moderation.timeout_user(server.id, target.id, mod.id, "5m", "spam")
      [log | _] = Moderation.list_audit_logs(server.id)
      assert log.action == "member_timed_out"
      assert log.target_id == target.id
    end
  end

  describe "timed_out?/2" do
    test "returns true when timed out", %{server: server, mod: mod, target: target} do
      Moderation.timeout_user(server.id, target.id, mod.id, "5m")
      assert Moderation.timed_out?(server.id, target.id)
    end

    test "returns false when not timed out", %{server: server, target: target} do
      refute Moderation.timed_out?(server.id, target.id)
    end
  end

  describe "remove_timeout/2" do
    test "removes the timeout", %{server: server, mod: mod, target: target} do
      Moderation.timeout_user(server.id, target.id, mod.id, "5m")
      Moderation.remove_timeout(server.id, target.id)
      refute Moderation.timed_out?(server.id, target.id)
    end
  end
end
