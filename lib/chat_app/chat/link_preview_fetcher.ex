defmodule ChatApp.Chat.LinkPreviewFetcher do
  @moduledoc """
  Fetches OpenGraph metadata from URLs found in messages.
  Spawns async tasks, rate-limited to 3 previews per message.
  """

  require Logger

  @max_previews_per_message 3
  @fetch_timeout 5_000

  @url_regex ~r/https?:\/\/[^\s<>"'|\\^`\[\]{}]+/

  def fetch_for_message(message) do
    urls =
      @url_regex
      |> Regex.scan(message.content || "")
      |> List.flatten()
      |> Enum.uniq()
      |> Enum.take(@max_previews_per_message)

    for url <- urls do
      Task.Supervisor.start_child(ChatApp.TaskSupervisor, fn ->
        case fetch_og_metadata(url) do
          {:ok, metadata} ->
            case ChatApp.Chat.create_link_preview(message.id, url, metadata) do
              {:ok, _preview} ->
                Phoenix.PubSub.broadcast(
                  ChatApp.PubSub,
                  "channel:#{message.channel_id}",
                  {:link_preview_ready, message.id}
                )

              {:error, _} ->
                :ok
            end

          {:error, reason} ->
            Logger.debug("Link preview fetch failed for #{url}: #{inspect(reason)}")
        end
      end)
    end
  end

  defp fetch_og_metadata(url) do
    case Req.get(url, receive_timeout: @fetch_timeout, redirect: true, max_redirects: 3) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        {:ok, parse_og_tags(body)}

      {:ok, %{status: status}} ->
        {:error, "HTTP #{status}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp parse_og_tags(html) do
    %{
      title: extract_meta(html, "og:title") || extract_title(html),
      description: extract_meta(html, "og:description"),
      image_url: extract_meta(html, "og:image")
    }
  end

  defp extract_meta(html, property) do
    case Regex.run(
           ~r/<meta[^>]*property="#{Regex.escape(property)}"[^>]*content="([^"]*)"/,
           html
         ) do
      [_, content] ->
        content

      nil ->
        case Regex.run(
               ~r/<meta[^>]*content="([^"]*)"[^>]*property="#{Regex.escape(property)}"/,
               html
             ) do
          [_, content] -> content
          nil -> nil
        end
    end
  end

  defp extract_title(html) do
    case Regex.run(~r/<title[^>]*>([^<]*)<\/title>/, html) do
      [_, title] -> String.trim(title)
      nil -> nil
    end
  end
end
