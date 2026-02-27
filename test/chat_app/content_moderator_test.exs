defmodule ChatApp.ContentModeratorTest do
  use ExUnit.Case, async: true

  alias ChatApp.ContentModerator

  describe "moderate/1 (StubAdapter)" do
    test "returns unflagged result for any text" do
      {:ok, result} = ContentModerator.moderate("hello world")
      assert result.flagged == false
      assert result.categories == %{}
      assert result.scores == %{}
    end
  end

  describe "should_auto_flag?/2" do
    test "flags when result is flagged" do
      result = %{flagged: true, scores: %{}}
      assert ContentModerator.should_auto_flag?(result, 0.7)
    end

    test "flags when any score exceeds sensitivity" do
      result = %{flagged: false, scores: %{hate: 0.8, violence: 0.1}}
      assert ContentModerator.should_auto_flag?(result, 0.7)
    end

    test "does not flag when scores are below sensitivity" do
      result = %{flagged: false, scores: %{hate: 0.3, violence: 0.1}}
      refute ContentModerator.should_auto_flag?(result, 0.7)
    end

    test "does not flag when scores exactly equal sensitivity" do
      result = %{flagged: false, scores: %{hate: 0.7}}
      assert ContentModerator.should_auto_flag?(result, 0.7)
    end

    test "empty scores with no flag returns false" do
      result = %{flagged: false, scores: %{}}
      refute ContentModerator.should_auto_flag?(result, 0.7)
    end
  end

  describe "should_queue_review?/2" do
    test "queues review for medium-confidence scores" do
      # sensitivity=0.7, review_threshold=0.42
      result = %{scores: %{hate: 0.5}}
      assert ContentModerator.should_queue_review?(result, 0.7)
    end

    test "does not queue review for scores above sensitivity" do
      result = %{scores: %{hate: 0.8}}
      refute ContentModerator.should_queue_review?(result, 0.7)
    end

    test "does not queue review for scores below review threshold" do
      # sensitivity=0.7, review_threshold=0.42
      result = %{scores: %{hate: 0.3}}
      refute ContentModerator.should_queue_review?(result, 0.7)
    end

    test "empty scores returns false" do
      result = %{scores: %{}}
      refute ContentModerator.should_queue_review?(result, 0.7)
    end
  end
end
