defmodule ChatApp.Moderation.AutomodTest do
  use ExUnit.Case, async: true

  alias ChatApp.Moderation.{Automod, AutomodRule}

  defp make_rule(attrs) do
    struct!(
      AutomodRule,
      Map.merge(
        %{name: "test", type: "keyword", pattern: "badword", action: "block", enabled: true},
        attrs
      )
    )
  end

  describe "keyword matching" do
    test "blocks messages containing keyword" do
      rules = [make_rule(%{pattern: "badword"})]
      assert {:blocked, _} = Automod.check_message("this has a badword in it", rules)
    end

    test "passes clean messages" do
      rules = [make_rule(%{pattern: "badword"})]
      assert {:ok, :pass} = Automod.check_message("this is clean", rules)
    end

    test "case insensitive matching" do
      rules = [make_rule(%{pattern: "BadWord"})]
      assert {:blocked, _} = Automod.check_message("BADWORD here", rules)
    end

    test "word boundary matching" do
      rules = [make_rule(%{pattern: "bad"})]
      assert {:blocked, _} = Automod.check_message("this is bad", rules)
      assert {:ok, :pass} = Automod.check_message("not badly done", rules)
    end

    test "comma-separated keywords" do
      rules = [make_rule(%{pattern: "spam, scam, phish"})]
      assert {:blocked, _} = Automod.check_message("this is a scam", rules)
      assert {:ok, :pass} = Automod.check_message("this is fine", rules)
    end
  end

  describe "regex matching" do
    test "blocks regex matches" do
      rules = [make_rule(%{type: "regex", pattern: "\\d{4}-\\d{4}-\\d{4}"})]
      assert {:blocked, _} = Automod.check_message("my code 1234-5678-9012", rules)
    end

    test "passes non-matching content" do
      rules = [make_rule(%{type: "regex", pattern: "\\d{4}-\\d{4}-\\d{4}"})]
      assert {:ok, :pass} = Automod.check_message("nothing here", rules)
    end

    test "handles invalid regex gracefully" do
      rules = [make_rule(%{type: "regex", pattern: "[invalid"})]
      assert {:ok, :pass} = Automod.check_message("anything", rules)
    end
  end

  describe "rule actions" do
    test "flag action returns :flagged" do
      rules = [make_rule(%{action: "flag"})]
      assert {:flagged, _} = Automod.check_message("this has a badword", rules)
    end

    test "disabled rules are skipped" do
      rules = [make_rule(%{enabled: false})]
      assert {:ok, :pass} = Automod.check_message("badword here", rules)
    end
  end

  describe "nil content" do
    test "passes nil content" do
      rules = [make_rule(%{})]
      assert {:ok, :pass} = Automod.check_message(nil, rules)
    end
  end
end
