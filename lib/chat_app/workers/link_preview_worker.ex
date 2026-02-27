defmodule ChatApp.Workers.LinkPreviewWorker do
  @moduledoc """
  Oban worker that fetches OpenGraph metadata for URLs found in messages.
  """
  use Oban.Worker, queue: :media, max_attempts: 3

  alias ChatApp.Chat
  alias ChatApp.Chat.LinkPreviewFetcher

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"message_id" => message_id, "channel_id" => channel_id, "url" => url}
      }) do
    case LinkPreviewFetcher.fetch_og_metadata(url) do
      {:ok, metadata} ->
        case Chat.create_link_preview(message_id, url, metadata) do
          {:ok, _preview} ->
            Phoenix.PubSub.broadcast(
              ChatApp.PubSub,
              "channel:#{channel_id}",
              {:link_preview_ready, message_id}
            )

            :ok

          {:error, _} ->
            :ok
        end

      {:error, reason} ->
        {:error, reason}
    end
  end
end
