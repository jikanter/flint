defmodule ChatApp.Chat.LinkPreviewFetcher do
  @moduledoc """
  Fetches OpenGraph metadata from URLs found in messages.
  Spawns async tasks, rate-limited to 3 previews per message.
  """

  require Logger
  import Bitwise

  @max_previews_per_message 3
  @fetch_timeout 5_000
  @url_regex ~r/https?:\/\/[^\s<>"'|\\^`\[\]{}]+/

  # Private/internal IP ranges that must not be fetched
  @blocked_ranges [
    # Loopback
    {127, 0, 0, 0, 8},
    # 10.0.0.0/8
    {10, 0, 0, 0, 8},
    # 172.16.0.0/12
    {172, 16, 0, 0, 12},
    # 192.168.0.0/16
    {192, 168, 0, 0, 16},
    # Link-local
    {169, 254, 0, 0, 16}
  ]

  def fetch_for_message(message) do
    urls =
      @url_regex
      |> Regex.scan(message.content || "")
      |> List.flatten()
      |> Enum.uniq()
      |> Enum.filter(&safe_url?/1)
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

  defp safe_url?(url) do
    uri = URI.parse(url)

    uri.scheme in ["http", "https"] and
      is_binary(uri.host) and
      uri.host != "" and
      not private_host?(uri.host)
  end

  defp private_host?(host) do
    # Block cloud metadata endpoints
    if host in ["metadata.google.internal", "metadata.google.com"] do
      true
    else
      case :inet.parse_address(String.to_charlist(host)) do
        {:ok, ip} -> private_ip?(ip)
        {:error, _} -> resolved_to_private?(host)
      end
    end
  end

  defp resolved_to_private?(host) do
    case :inet.getaddr(String.to_charlist(host), :inet) do
      {:ok, ip} -> private_ip?(ip)
      {:error, _} -> false
    end
  end

  defp private_ip?(ip) when is_tuple(ip) and tuple_size(ip) == 4 do
    Enum.any?(@blocked_ranges, fn {a, b, c, d, prefix_len} ->
      mask = bsl(0xFFFFFFFF, 32 - prefix_len) |> band(0xFFFFFFFF)
      ip_int = bsl(elem(ip, 0), 24) + bsl(elem(ip, 1), 16) + bsl(elem(ip, 2), 8) + elem(ip, 3)
      net_int = bsl(a, 24) + bsl(b, 16) + bsl(c, 8) + d
      band(ip_int, mask) == band(net_int, mask)
    end)
  end

  defp private_ip?(_), do: false
end
