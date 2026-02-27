defmodule ChatApp.AnalyticsTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Analytics

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  describe "upsert_daily_stat/3" do
    test "creates a new daily stat" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      assert {:ok, stat} =
               Analytics.upsert_daily_stat(server.id, ~D[2026-02-26], %{
                 member_count: 10,
                 messages_count: 50,
                 active_users: 5,
                 joins: 3,
                 leaves: 1
               })

      assert stat.member_count == 10
      assert stat.messages_count == 50
    end

    test "upserts on conflict" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      {:ok, _} =
        Analytics.upsert_daily_stat(server.id, ~D[2026-02-26], %{
          member_count: 10,
          messages_count: 50,
          active_users: 5,
          joins: 3,
          leaves: 1
        })

      {:ok, stat} =
        Analytics.upsert_daily_stat(server.id, ~D[2026-02-26], %{
          member_count: 15,
          messages_count: 75,
          active_users: 8,
          joins: 5,
          leaves: 2
        })

      assert stat.member_count == 15
      assert stat.messages_count == 75
    end
  end

  describe "growth_chart/2" do
    test "returns stats in date order" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      for i <- 1..3 do
        Analytics.upsert_daily_stat(server.id, Date.add(Date.utc_today(), -i), %{
          member_count: i * 10,
          messages_count: i * 5,
          active_users: i,
          joins: 1,
          leaves: 0
        })
      end

      chart = Analytics.growth_chart(server.id, 7)
      assert length(chart) == 3
      assert hd(chart).date < List.last(chart).date
    end
  end

  describe "engagement_stats/2" do
    test "returns aggregate stats" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      for i <- 1..3 do
        Analytics.upsert_daily_stat(server.id, Date.add(Date.utc_today(), -i), %{
          member_count: 10,
          messages_count: 10,
          active_users: 5,
          joins: 2,
          leaves: 1
        })
      end

      stats = Analytics.engagement_stats(server.id, 7)
      assert stats.total_messages == 30
      assert stats.total_joins == 6
    end
  end
end
