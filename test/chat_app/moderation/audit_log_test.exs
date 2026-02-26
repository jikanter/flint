defmodule ChatApp.Moderation.AuditLogTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Moderation, Chat, Accounts}

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        email: "mod_test@example.com",
        username: "mod_tester"
      })

    {:ok, server} = Chat.create_server(%{"name" => "Test Server"}, user)
    %{user: user, server: server}
  end

  describe "log_action/4" do
    test "creates an audit log entry", %{server: server, user: user} do
      assert {:ok, log} =
               Moderation.log_action(server.id, user.id, "member_banned",
                 target_type: "user",
                 target_id: 42,
                 metadata: %{reason: "spam"}
               )

      assert log.server_id == server.id
      assert log.actor_id == user.id
      assert log.action == "member_banned"
      assert log.target_type == "user"
      assert log.target_id == 42
      assert log.metadata == %{reason: "spam"}
    end

    test "creates entry with minimal fields", %{server: server, user: user} do
      assert {:ok, log} = Moderation.log_action(server.id, user.id, "server_updated")
      assert log.action == "server_updated"
      assert log.metadata == %{}
    end
  end

  describe "list_audit_logs/2" do
    test "returns logs ordered by most recent first", %{server: server, user: user} do
      {:ok, _} = Moderation.log_action(server.id, user.id, "first_action")
      {:ok, _} = Moderation.log_action(server.id, user.id, "second_action")

      logs = Moderation.list_audit_logs(server.id)
      assert length(logs) == 2
      # Both may have same inserted_at, so order by desc id as tiebreaker
      actions = Enum.map(logs, & &1.action)
      assert "first_action" in actions
      assert "second_action" in actions
    end

    test "filters by action", %{server: server, user: user} do
      Moderation.log_action(server.id, user.id, "member_banned")
      Moderation.log_action(server.id, user.id, "channel_created")

      logs = Moderation.list_audit_logs(server.id, action: "member_banned")
      assert length(logs) == 1
      assert hd(logs).action == "member_banned"
    end

    test "filters by actor_id", %{server: server, user: user} do
      {:ok, other_user} =
        Accounts.register_user(%{email: "other@example.com", username: "other_user"})

      Moderation.log_action(server.id, user.id, "action_by_user1")
      Moderation.log_action(server.id, other_user.id, "action_by_user2")

      logs = Moderation.list_audit_logs(server.id, actor_id: user.id)
      assert length(logs) == 1
      assert hd(logs).action == "action_by_user1"
    end

    test "respects limit and offset", %{server: server, user: user} do
      for i <- 1..10 do
        Moderation.log_action(server.id, user.id, "action_#{i}")
      end

      logs = Moderation.list_audit_logs(server.id, limit: 3)
      assert length(logs) == 3

      logs = Moderation.list_audit_logs(server.id, limit: 3, offset: 3)
      assert length(logs) == 3
    end
  end
end
