defmodule ChatApp.ContentModerator do
  @moduledoc """
  AI content moderation with adapter pattern.
  Uses StubAdapter by default (passes everything).
  Configure :content_moderator_adapter for production (e.g., OpenAIAdapter).
  """

  @adapter Application.compile_env(
             :chat_app,
             :content_moderator_adapter,
             ChatApp.ContentModerator.StubAdapter
           )

  @doc """
  Scores message content for policy violations.
  Returns `{:ok, %{flagged: bool, categories: map, scores: map}}`.
  """
  def moderate(text) do
    @adapter.moderate(text)
  end

  @doc """
  Returns true if the moderation result should trigger auto-flagging.
  """
  def should_auto_flag?(%{flagged: flagged, scores: scores}, sensitivity) do
    flagged || Enum.any?(scores, fn {_cat, score} -> score >= sensitivity end)
  end

  @doc """
  Returns true if the result warrants human review (medium confidence).
  """
  def should_queue_review?(%{scores: scores}, sensitivity) do
    review_threshold = sensitivity * 0.6

    Enum.any?(scores, fn {_cat, score} ->
      score >= review_threshold && score < sensitivity
    end)
  end

  # --- Adapters ---

  defmodule StubAdapter do
    @moduledoc "Stub adapter that passes all content (for development)."

    def moderate(_text) do
      {:ok,
       %{
         flagged: false,
         categories: %{},
         scores: %{}
       }}
    end
  end

  defmodule OpenAIAdapter do
    @moduledoc "Placeholder for OpenAI Moderation API integration."

    def moderate(_text) do
      # TODO: Call OpenAI Moderation API
      # POST https://api.openai.com/v1/moderations
      {:ok, %{flagged: false, categories: %{}, scores: %{}}}
    end
  end
end
