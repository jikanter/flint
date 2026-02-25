defmodule ChatApp.Chat.LinkPreviewSsrfTest do
  @moduledoc """
  Regression tests for SSRF protection in LinkPreviewFetcher.

  Bug #25: Link preview fetcher had no URL validation, allowing SSRF attacks
  against internal networks, cloud metadata endpoints, and localhost services.

  Tests verify that dangerous URLs are filtered before any HTTP request is made.
  We check that fetch_for_message returns [] (no tasks spawned) for blocked URLs.
  """
  use ExUnit.Case, async: true

  alias ChatApp.Chat.LinkPreviewFetcher

  describe "SSRF protection - blocked URLs return no tasks" do
    test "blocks localhost URLs" do
      message = %{id: 1, content: "check http://localhost:4000/secret", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks 127.0.0.1 URLs" do
      message = %{id: 1, content: "check http://127.0.0.1:4000/admin", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks 127.x.x.x range" do
      message = %{id: 1, content: "check http://127.0.0.2/test", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks private 10.x.x.x URLs" do
      message = %{id: 1, content: "check http://10.0.0.1/internal", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks private 192.168.x.x URLs" do
      message = %{id: 1, content: "check http://192.168.1.1/router", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks private 172.16.x.x URLs" do
      message = %{id: 1, content: "check http://172.16.0.1/internal", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks link-local 169.254.x.x URLs (cloud metadata)" do
      message = %{
        id: 1,
        content: "check http://169.254.169.254/latest/meta-data/",
        channel_id: 1
      }

      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks Google Cloud metadata endpoint" do
      message = %{
        id: 1,
        content: "check http://metadata.google.internal/computeMetadata/v1/",
        channel_id: 1
      }

      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "blocks metadata.google.com" do
      message = %{id: 1, content: "check http://metadata.google.com/test", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end
  end

  describe "SSRF protection - safe URLs pass filter" do
    # We can't fully test that public URLs get fetched without DB access,
    # but we verify they produce task results (non-empty list).
    # The tasks will fail to connect/write but that's OK — the point is
    # they weren't filtered out.

    test "does not block public IP URLs" do
      message = %{id: 1, content: "check http://8.8.8.8/test", channel_id: 1}
      result = LinkPreviewFetcher.fetch_for_message(message)
      # Non-empty = URL passed the filter and a task was spawned
      assert length(result) == 1
    end

    test "does not block public domain URLs" do
      message = %{id: 1, content: "check https://example.com", channel_id: 1}
      result = LinkPreviewFetcher.fetch_for_message(message)
      assert length(result) == 1
    end
  end

  describe "SSRF protection - edge cases" do
    test "handles messages with no URLs" do
      message = %{id: 1, content: "just a regular message", channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "handles nil content" do
      message = %{id: 1, content: nil, channel_id: 1}
      assert LinkPreviewFetcher.fetch_for_message(message) == []
    end

    test "filters blocked URLs while keeping valid ones in same message" do
      message = %{
        id: 1,
        content: "see http://localhost:4000 and https://example.com",
        channel_id: 1
      }

      result = LinkPreviewFetcher.fetch_for_message(message)
      # Only the public URL should pass the filter
      assert length(result) == 1
    end
  end
end
