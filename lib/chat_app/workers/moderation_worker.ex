defmodule ChatApp.Workers.ModerationWorker do
  @moduledoc """
  Oban worker that asynchronously scores messages via ContentModerator.
  Auto-creates reports for high-confidence violations.
  """

  use Oban.Worker, queue: :default, max_attempts: 3

  alias ChatApp.Chat
  alias ChatApp.ContentModerator
  alias ChatApp.Moderation

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"message_id" => message_id, "server_id" => server_id}}) do
    case Chat.get_message(message_id) do
      nil ->
        :ok

      message ->
        content = message.content || ""

        if content != "" do
          case ContentModerator.moderate(content) do
            {:ok, result} ->
              server = Chat.get_server!(server_id)
              sensitivity = server.moderation_sensitivity

              cond do
                ContentModerator.should_auto_flag?(result, sensitivity) ->
                  Moderation.create_report(%{
                    server_id: server_id,
                    reported_user_id: message.user_id,
                    message_id: message_id,
                    reason: "automod",
                    description: "Auto-flagged by AI moderation"
                  })

                ContentModerator.should_queue_review?(result, sensitivity) ->
                  Moderation.create_report(%{
                    server_id: server_id,
                    reported_user_id: message.user_id,
                    message_id: message_id,
                    reason: "automod",
                    description: "Queued for review by AI moderation"
                  })

                true ->
                  :ok
              end

            {:error, _reason} ->
              :ok
          end
        end

        :ok
    end
  end
end
