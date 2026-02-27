defmodule ChatApp.UploadsTest do
  use ExUnit.Case, async: true

  alias ChatApp.Uploads

  @moduletag :tmp_dir

  describe "store/3 with local adapter" do
    test "stores file and returns local URL", %{tmp_dir: _tmp_dir} do
      # Create a temp source file
      source = Path.join(System.tmp_dir!(), "upload_test_#{System.unique_integer([:positive])}")
      File.write!(source, "test content")

      key = "test/#{System.unique_integer([:positive])}-file.txt"
      assert {:ok, url} = Uploads.store(source, key)
      assert url == "/uploads/#{key}"

      # Verify file was copied
      dest = Path.join([:code.priv_dir(:chat_app), "static", "uploads", key])
      assert File.exists?(dest)

      # Cleanup
      File.rm(source)
      File.rm(dest)
    end
  end

  describe "url/1" do
    test "returns local URL path" do
      assert Uploads.url("test/image.png") == "/uploads/test/image.png"
    end
  end
end
