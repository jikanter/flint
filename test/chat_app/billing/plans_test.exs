defmodule ChatApp.Billing.PlansTest do
  use ExUnit.Case, async: true

  alias ChatApp.Billing.Plans

  describe "get/1" do
    test "returns free plan for nil" do
      plan = Plans.get(nil)
      assert plan.name == "Free"
      assert plan.max_file_size == 8_000_000
    end

    test "returns free plan for unknown keys" do
      plan = Plans.get("unknown")
      assert plan.name == "Free"
    end

    test "returns pro monthly plan" do
      plan = Plans.get("pro_monthly")
      assert plan.name == "Pro (Monthly)"
      assert plan.max_file_size == 50_000_000
      assert plan.max_servers_owned == 10
      assert plan.server_insights == true
    end

    test "returns pro annual plan" do
      plan = Plans.get("pro_annual")
      assert plan.name == "Pro (Annual)"
      assert plan.max_file_size == 50_000_000
    end
  end

  describe "limit/2" do
    test "returns specific limit value" do
      assert Plans.limit("free", :max_file_size) == 8_000_000
      assert Plans.limit("pro_monthly", :max_file_size) == 50_000_000
    end
  end

  describe "pro?/1" do
    test "returns true for pro plans" do
      assert Plans.pro?("pro_monthly")
      assert Plans.pro?("pro_annual")
    end

    test "returns false for free" do
      refute Plans.pro?("free")
      refute Plans.pro?(nil)
    end
  end
end
