defmodule ChatApp.FeatureGateTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.FeatureGate
  alias ChatApp.Accounts.User

  describe "limit/2" do
    test "returns free limits for free user" do
      user = %User{subscription_status: "free", subscription_plan: nil}
      assert FeatureGate.limit(user, :max_file_size) == 8_000_000
      assert FeatureGate.limit(user, :max_servers_owned) == 3
    end

    test "returns pro limits for active pro user" do
      user = %User{subscription_status: "active", subscription_plan: "pro_monthly"}
      assert FeatureGate.limit(user, :max_file_size) == 50_000_000
      assert FeatureGate.limit(user, :max_servers_owned) == 10
    end

    test "returns free limits for expired/cancelled user" do
      user = %User{subscription_status: "canceled", subscription_plan: "pro_monthly"}
      assert FeatureGate.limit(user, :max_file_size) == 8_000_000
    end
  end

  describe "allowed?/2" do
    test "returns false for free user on pro features" do
      user = %User{subscription_status: "free", subscription_plan: nil}
      refute FeatureGate.allowed?(user, :server_insights)
    end

    test "returns true for pro user on pro features" do
      user = %User{subscription_status: "active", subscription_plan: "pro_annual"}
      assert FeatureGate.allowed?(user, :server_insights)
    end
  end

  describe "pro?/1" do
    test "returns true for active pro user" do
      user = %User{subscription_status: "active", subscription_plan: "pro_monthly"}
      assert FeatureGate.pro?(user)
    end

    test "returns false for free user" do
      user = %User{subscription_status: "free", subscription_plan: nil}
      refute FeatureGate.pro?(user)
    end

    test "returns false for past_due user" do
      user = %User{subscription_status: "past_due", subscription_plan: "pro_monthly"}
      refute FeatureGate.pro?(user)
    end
  end

  describe "check/2" do
    test "returns :ok for allowed features" do
      user = %User{subscription_status: "active", subscription_plan: "pro_monthly"}
      assert :ok = FeatureGate.check(user, :server_insights)
    end

    test "returns error for gated features on free plan" do
      user = %User{subscription_status: "free", subscription_plan: nil}
      assert {:error, :upgrade_required} = FeatureGate.check(user, :server_insights)
    end
  end
end
