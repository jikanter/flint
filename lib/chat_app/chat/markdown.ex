defmodule ChatApp.Chat.Markdown do
  @moduledoc """
  Renders message content as safe HTML with markdown formatting.
  Supports bold, italic, strikethrough, inline code, and code blocks.
  All other HTML tags are stripped for XSS prevention.
  """

  @allowed_tags ~w(strong em del code pre p br ul ol li span)

  def render(nil), do: ""
  def render(""), do: ""

  def render(content) when is_binary(content) do
    content
    |> Earmark.as_html!(compact_output: true, escape: true)
    |> strip_disallowed_tags()
    |> render_spoilers()
  end

  def render_with_emojis(content, custom_emojis) do
    rendered = render(content)

    Enum.reduce(custom_emojis, rendered, fn emoji, acc ->
      String.replace(
        acc,
        ":#{emoji.name}:",
        ~s(<img src="#{emoji.image_path}" alt=":#{emoji.name}:" class="inline-block w-5 h-5 align-text-bottom" />)
      )
    end)
  end

  # Apply spoiler syntax (||text||) outside of code blocks.
  # Splits HTML on code/pre boundaries to avoid transforming code content.
  defp render_spoilers(html) do
    # Split on code and pre blocks, only apply spoilers to non-code parts
    parts =
      Regex.split(~r/(<code[^>]*>.*?<\/code>|<pre[^>]*>.*?<\/pre>)/s, html,
        include_captures: true
      )

    Enum.map(parts, fn part ->
      if Regex.match?(~r/^<(code|pre)/i, part) do
        part
      else
        Regex.replace(~r/\|\|(.+?)\|\|/s, part, fn _, inner ->
          ~s[<span class="spoiler" onclick="this.classList.toggle('revealed')">#{inner}</span>]
        end)
      end
    end)
    |> Enum.join()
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
