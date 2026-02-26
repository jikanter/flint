defmodule ChatApp.ContentScannerTest do
  use ExUnit.Case, async: true

  alias ChatApp.ContentScanner

  describe "scan/1" do
    test "returns :scan_unavailable when ClamAV is not running" do
      # ClamAV is not running in test, so it should gracefully degrade
      assert {:ok, :scan_unavailable} = ContentScanner.scan("test file contents")
    end

    test "returns :scan_unavailable for non-binary input" do
      assert {:ok, :scan_unavailable} = ContentScanner.scan(nil)
      assert {:ok, :scan_unavailable} = ContentScanner.scan(123)
    end

    test "returns :scan_unavailable for empty binary" do
      assert {:ok, :scan_unavailable} = ContentScanner.scan(<<>>)
    end
  end
end
