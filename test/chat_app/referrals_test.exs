defmodule ChatApp.ReferralsTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Referrals

  import ChatApp.AccountsFixtures

  describe "generate_referral_code/1" do
    test "generates a unique code" do
      user = user_fixture()
      assert is_nil(user.referral_code)

      {:ok, updated} = Referrals.generate_referral_code(user)
      assert is_binary(updated.referral_code)
      assert String.length(updated.referral_code) > 0
    end

    test "does not regenerate if code exists" do
      user = user_fixture()
      {:ok, user} = Referrals.generate_referral_code(user)
      code = user.referral_code

      {:ok, user2} = Referrals.generate_referral_code(user)
      assert user2.referral_code == code
    end
  end

  describe "get_user_by_referral_code/1" do
    test "finds user by code" do
      user = user_fixture()
      {:ok, user} = Referrals.generate_referral_code(user)

      found = Referrals.get_user_by_referral_code(user.referral_code)
      assert found.id == user.id
    end

    test "returns nil for unknown code" do
      assert is_nil(Referrals.get_user_by_referral_code("nonexistent"))
    end
  end

  describe "referral_stats/1" do
    test "returns zero stats for new user" do
      user = user_fixture()
      stats = Referrals.referral_stats(user.id)
      assert stats.total_referred == 0
      assert stats.rewards_earned == 0
    end
  end

  describe "process_referral_reward/1" do
    test "returns no_referrer for user without referral" do
      user = user_fixture()
      assert {:ok, :no_referrer} = Referrals.process_referral_reward(user)
    end
  end
end
