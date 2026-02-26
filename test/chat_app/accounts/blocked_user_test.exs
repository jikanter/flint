defmodule ChatApp.Accounts.BlockedUserTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Accounts

  setup do
    {:ok, user1} = Accounts.register_user(%{email: "user1@test.com", username: "user_one"})
    {:ok, user2} = Accounts.register_user(%{email: "user2@test.com", username: "user_two"})
    %{user1: user1, user2: user2}
  end

  describe "block_user/2" do
    test "blocks a user", %{user1: user1, user2: user2} do
      assert {:ok, _block} = Accounts.block_user(user1.id, user2.id)
      assert Accounts.blocked?(user1.id, user2.id)
    end

    test "cannot block same user twice", %{user1: user1, user2: user2} do
      assert {:ok, _} = Accounts.block_user(user1.id, user2.id)
      assert {:error, _} = Accounts.block_user(user1.id, user2.id)
    end
  end

  describe "unblock_user/2" do
    test "unblocks a user", %{user1: user1, user2: user2} do
      {:ok, _} = Accounts.block_user(user1.id, user2.id)
      assert {:ok, _} = Accounts.unblock_user(user1.id, user2.id)
      refute Accounts.blocked?(user1.id, user2.id)
    end

    test "returns error when not blocked", %{user1: user1, user2: user2} do
      assert {:error, :not_found} = Accounts.unblock_user(user1.id, user2.id)
    end
  end

  describe "blocked?/2" do
    test "returns false when not blocked", %{user1: user1, user2: user2} do
      refute Accounts.blocked?(user1.id, user2.id)
    end

    test "block is directional", %{user1: user1, user2: user2} do
      {:ok, _} = Accounts.block_user(user1.id, user2.id)
      assert Accounts.blocked?(user1.id, user2.id)
      refute Accounts.blocked?(user2.id, user1.id)
    end
  end

  describe "blocked_user_ids/1" do
    test "returns set of blocked user IDs", %{user1: user1, user2: user2} do
      {:ok, user3} = Accounts.register_user(%{email: "user3@test.com", username: "user_three"})
      Accounts.block_user(user1.id, user2.id)
      Accounts.block_user(user1.id, user3.id)

      ids = Accounts.blocked_user_ids(user1.id)
      assert MapSet.member?(ids, user2.id)
      assert MapSet.member?(ids, user3.id)
      assert MapSet.size(ids) == 2
    end
  end
end
