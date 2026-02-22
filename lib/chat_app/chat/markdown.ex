defmodule ChatApp.Chat.Markdown do
  @moduledoc """
  Renders message content as safe HTML with markdown formatting.
  Supports bold, italic, strikethrough, inline code, and code blocks.
  All other HTML tags are stripped for XSS prevention.
  """

  @allowed_tags ~w(strong em del code pre p br ul ol li)

  def render(nil), do: ""
  def render(""), do: ""

  def render(content) when is_binary(content) do
    content
    |> Earmark.as_html!(compact_output: true, escape: true)
    |> strip_disallowed_tags()
  end

  defp strip_disallowed_tags(html) do
    # Remove any tags not in the allowed list
    Regex.replace(~r/<\/?([a-zA-Z][a-zA-Z0-9]*)[^>]*>/, html, fn full, tag ->
      if String.downcase(tag) in @allowed_tags do
        full
      else
        ""
      end
    end)
  end
end
