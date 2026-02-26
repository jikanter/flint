defmodule ChatApp.Moderation.MentionSpamTest do
  use ExUnit.Case, async: true

  alias ChatApp.Moderation

  describe "check_mentions/4" do
    test "allows normal messages" do
      assert :ok = Moderation.check_mentions("Hello @user1 @user2", 1, 1)
    end

    test "allows up to 5 mentions" do
      content = "@one @two @three @four @five"
      assert :ok = Moderation.check_mentions(content, 1, 1)
    end

    test "blocks messages with more than 5 mentions" do
      content = "@one @two @three @four @five @six"
      assert {:error, :mention_spam} = Moderation.check_mentions(content, 1, 1)
    end

    test "moderators bypass mention limit" do
      content = "@one @two @three @four @five @six @seven @eight"
      assert :ok = Moderation.check_mentions(content, 1, 1, moderator: true)
    end

    test "handles nil content" do
      assert :ok = Moderation.check_mentions(nil, 1, 1)
    end
  end
end
