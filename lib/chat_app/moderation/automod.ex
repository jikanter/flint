defmodule ChatApp.Moderation.Automod do
  @moduledoc """
  AutoMod matching engine. Checks message content against server rules.
  """

  alias ChatApp.Moderation.AutomodRule

  @doc """
  Check message content against a list of automod rules.
  Returns {:ok, :pass}, {:blocked, rule}, or {:flagged, rule}.
  """
  def check_message(content, rules) when is_binary(content) do
    rules
    |> Enum.filter(& &1.enabled)
    |> Enum.reduce_while({:ok, :pass}, fn rule, _acc ->
      if matches?(content, rule) do
        case rule.action do
          "block" -> {:halt, {:blocked, rule}}
          "flag" -> {:halt, {:flagged, rule}}
        end
      else
        {:cont, {:ok, :pass}}
      end
    end)
  end

  def check_message(_, _rules), do: {:ok, :pass}

  defp matches?(content, %AutomodRule{type: "keyword", pattern: pattern}) do
    # Word-boundary matching for keywords (case insensitive)
    pattern
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.any?(fn keyword ->
      escaped = Regex.escape(keyword)
      regex = Regex.compile!("\\b#{escaped}\\b", "i")
      Regex.match?(regex, content)
    end)
  end

  defp matches?(content, %AutomodRule{type: "regex", pattern: pattern}) do
    case Regex.compile(pattern, "i") do
      {:ok, regex} -> Regex.match?(regex, content)
      {:error, _} -> false
    end
  end
end
