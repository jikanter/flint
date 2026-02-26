defmodule ChatApp.Moderation.ReportTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Moderation, Chat, Accounts}

  setup do
    {:ok, reporter} = Accounts.register_user(%{email: "reporter@test.com", username: "reporter"})
    {:ok, reported} = Accounts.register_user(%{email: "reported@test.com", username: "reported"})
    {:ok, mod} = Accounts.register_user(%{email: "mod@test.com", username: "the_mod"})
    {:ok, server} = Chat.create_server(%{"name" => "Test Server"}, mod)
    %{reporter: reporter, reported: reported, mod: mod, server: server}
  end

  describe "create_report/1" do
    test "creates a report", %{server: server, reporter: reporter, reported: reported} do
      assert {:ok, report} =
               Moderation.create_report(%{
                 "server_id" => server.id,
                 "reporter_id" => reporter.id,
                 "reported_user_id" => reported.id,
                 "reason" => "spam",
                 "description" => "Keeps spamming links"
               })

      assert report.status == "pending"
      assert report.reason == "spam"
    end
  end

  describe "list_reports/2" do
    test "lists reports for server", %{server: server, reporter: reporter, reported: reported} do
      Moderation.create_report(%{
        "server_id" => server.id,
        "reporter_id" => reporter.id,
        "reported_user_id" => reported.id,
        "reason" => "spam"
      })

      reports = Moderation.list_reports(server.id)
      assert length(reports) == 1
    end

    test "filters by status", %{server: server, reporter: reporter, reported: reported} do
      {:ok, report} =
        Moderation.create_report(%{
          "server_id" => server.id,
          "reporter_id" => reporter.id,
          "reported_user_id" => reported.id,
          "reason" => "spam"
        })

      Moderation.resolve_report(report.id, reporter.id, %{"status" => "resolved"})

      assert Moderation.list_reports(server.id, status: "pending") == []
      assert length(Moderation.list_reports(server.id, status: "resolved")) == 1
    end
  end

  describe "resolve_report/3" do
    test "resolves a report", %{server: server, reporter: reporter, reported: reported, mod: mod} do
      {:ok, report} =
        Moderation.create_report(%{
          "server_id" => server.id,
          "reporter_id" => reporter.id,
          "reported_user_id" => reported.id,
          "reason" => "harassment"
        })

      assert {:ok, resolved} =
               Moderation.resolve_report(report.id, mod.id, %{
                 "status" => "resolved",
                 "note" => "Warned the user"
               })

      assert resolved.status == "resolved"
      assert resolved.resolution_note == "Warned the user"
      assert resolved.reviewer_id == mod.id
    end
  end

  describe "pending_report_count/1" do
    test "counts pending reports", %{server: server, reporter: reporter, reported: reported} do
      Moderation.create_report(%{
        "server_id" => server.id,
        "reporter_id" => reporter.id,
        "reported_user_id" => reported.id,
        "reason" => "spam"
      })

      assert Moderation.pending_report_count(server.id) == 1
    end
  end
end
