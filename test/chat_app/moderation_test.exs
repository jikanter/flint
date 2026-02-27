defmodule ChatApp.ModerationTest do
  use ChatApp.DataCase

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  alias ChatApp.{Chat, Moderation}

  describe "appeals" do
    setup do
      {server, owner} = server_fixture()
      victim = user_fixture()
      Chat.create_membership(server, victim)
      {:ok, %{ban: ban}} = Chat.ban_member(server, victim.id, owner.id, "test ban")
      %{server: server, owner: owner, victim: victim, ban: ban}
    end

    test "create_appeal/1 creates pending appeal", %{ban: ban, victim: victim} do
      {:ok, appeal} =
        Moderation.create_appeal(%{
          ban_id: ban.id,
          user_id: victim.id,
          reason: "I was wrongly banned"
        })

      assert appeal.status == "pending"
      assert appeal.reason == "I was wrongly banned"
    end

    test "list_appeals/2 returns appeals for server", %{server: server, ban: ban, victim: victim} do
      Moderation.create_appeal(%{ban_id: ban.id, user_id: victim.id, reason: "Please reconsider"})
      appeals = Moderation.list_appeals(server.id)
      assert length(appeals) >= 1
    end

    test "resolve_appeal/4 overturns ban", %{
      server: server,
      ban: ban,
      victim: victim,
      owner: owner
    } do
      {:ok, appeal} =
        Moderation.create_appeal(%{ban_id: ban.id, user_id: victim.id, reason: "Mistake"})

      {:ok, resolved} =
        Moderation.resolve_appeal(appeal.id, owner.id, "overturned", "Was a mistake")

      assert resolved.status == "overturned"
      refute Chat.banned?(victim.id, server.id)
    end

    test "resolve_appeal/4 upholds ban", %{server: server, ban: ban, victim: victim, owner: owner} do
      {:ok, appeal} =
        Moderation.create_appeal(%{ban_id: ban.id, user_id: victim.id, reason: "Please"})

      {:ok, resolved} = Moderation.resolve_appeal(appeal.id, owner.id, "upheld")
      assert resolved.status == "upheld"
      assert Chat.banned?(victim.id, server.id)
    end

    test "pending_appeal_count/1 counts pending appeals", %{
      server: server,
      ban: ban,
      victim: victim
    } do
      assert Moderation.pending_appeal_count(server.id) == 0
      Moderation.create_appeal(%{ban_id: ban.id, user_id: victim.id, reason: "Test"})
      assert Moderation.pending_appeal_count(server.id) == 1
    end
  end

  describe "DMCA claims" do
    test "create_dmca_claim/1 creates claim" do
      {:ok, claim} =
        Moderation.create_dmca_claim(%{
          claimant_name: "John Doe",
          claimant_email: "john@example.com",
          content_url: "https://flint.chat/server/1/channel/2",
          description: "My copyrighted image was posted without permission"
        })

      assert claim.status == "pending"
      assert claim.claimant_name == "John Doe"
    end

    test "list_dmca_claims/1 returns claims" do
      Moderation.create_dmca_claim(%{
        claimant_name: "Jane",
        claimant_email: "jane@example.com",
        content_url: "https://example.com",
        description: "Stolen content"
      })

      claims = Moderation.list_dmca_claims()
      assert length(claims) >= 1
    end

    test "resolve_dmca_claim/3 updates claim status" do
      reviewer = user_fixture()

      {:ok, claim} =
        Moderation.create_dmca_claim(%{
          claimant_name: "Test",
          claimant_email: "test@test.com",
          content_url: "https://example.com",
          description: "Test"
        })

      {:ok, resolved} =
        Moderation.resolve_dmca_claim(claim.id, reviewer.id, %{
          status: "upheld",
          resolution_note: "Content removed"
        })

      assert resolved.status == "upheld"
      assert resolved.reviewed_by_id == reviewer.id
    end
  end

  describe "transparency stats" do
    test "transparency_stats/1 returns quarterly data" do
      stats = Moderation.transparency_stats(2)
      assert length(stats) == 2

      assert Enum.all?(stats, fn s ->
               Map.has_key?(s, :period) &&
                 Map.has_key?(s, :reports) &&
                 Map.has_key?(s, :bans) &&
                 Map.has_key?(s, :appeals) &&
                 Map.has_key?(s, :dmca)
             end)
    end
  end
end
