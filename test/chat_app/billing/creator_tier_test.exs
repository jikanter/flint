defmodule ChatApp.Billing.CreatorTierTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Billing

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  describe "creator tiers" do
    setup do
      user = user_fixture()
      {server, _user} = server_fixture(user)
      %{user: user, server: server}
    end

    test "create_creator_tier/2 creates a tier", %{server: server} do
      attrs = %{name: "Supporter", price_cents: 500, currency: "usd"}
      assert {:ok, tier} = Billing.create_creator_tier(server.id, attrs)
      assert tier.name == "Supporter"
      assert tier.price_cents == 500
      assert tier.server_id == server.id
      assert tier.active == true
    end

    test "list_tiers/1 returns active tiers", %{server: server} do
      {:ok, _} = Billing.create_creator_tier(server.id, %{name: "Tier 1", price_cents: 500})
      {:ok, _} = Billing.create_creator_tier(server.id, %{name: "Tier 2", price_cents: 1000})

      tiers = Billing.list_tiers(server.id)
      assert length(tiers) == 2
    end

    test "update_tier/2 updates a tier", %{server: server} do
      {:ok, tier} = Billing.create_creator_tier(server.id, %{name: "Old", price_cents: 500})
      {:ok, updated} = Billing.update_tier(tier, %{name: "New"})
      assert updated.name == "New"
    end
  end
end
