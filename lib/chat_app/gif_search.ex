defmodule ChatApp.GifSearch do
  @moduledoc """
  Tenor GIF API client with ETS caching (5-minute TTL).
  """

  @cache_table :gif_search_cache
  @cache_ttl_ms :timer.minutes(5)
  @tenor_base "https://tenor.googleapis.com/v2"

  def init_cache do
    :ets.new(@cache_table, [:named_table, :public, read_concurrency: true])
  end

  def search(query, limit \\ 20) do
    cache_key = {:search, query, limit}

    case get_cached(cache_key) do
      {:ok, results} -> {:ok, results}
      :miss -> fetch_and_cache(cache_key, "/search", %{q: query, limit: limit})
    end
  end

  def trending(limit \\ 20) do
    cache_key = {:trending, limit}

    case get_cached(cache_key) do
      {:ok, results} -> {:ok, results}
      :miss -> fetch_and_cache(cache_key, "/featured", %{limit: limit})
    end
  end

  defp get_cached(key) do
    case :ets.lookup(@cache_table, key) do
      [{^key, results, inserted_at}] ->
        if System.monotonic_time(:millisecond) - inserted_at < @cache_ttl_ms do
          {:ok, results}
        else
          :ets.delete(@cache_table, key)
          :miss
        end

      [] ->
        :miss
    end
  rescue
    ArgumentError -> :miss
  end

  defp fetch_and_cache(cache_key, path, params) do
    case api_key() do
      nil ->
        {:error, :no_api_key}

      key ->
        params = Map.put(params, :key, key)
        url = "#{@tenor_base}#{path}?#{URI.encode_query(params)}"

        case Req.get(url) do
          {:ok, %{status: 200, body: %{"results" => results}}} ->
            gifs = Enum.map(results, &parse_result/1)
            :ets.insert(@cache_table, {cache_key, gifs, System.monotonic_time(:millisecond)})
            {:ok, gifs}

          {:ok, %{status: status}} ->
            {:error, {:api_error, status}}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp parse_result(result) do
    media = result["media_formats"] || %{}
    gif = media["gif"] || %{}
    tinygif = media["tinygif"] || %{}
    mp4 = media["mp4"] || %{}

    %{
      id: result["id"],
      title: result["title"] || "",
      url: gif["url"],
      preview_url: tinygif["url"],
      mp4_url: mp4["url"],
      width: gif["dims"] |> List.first(),
      height: gif["dims"] |> List.last()
    }
  end

  defp api_key do
    Application.get_env(:chat_app, :tenor_api_key)
  end
end
