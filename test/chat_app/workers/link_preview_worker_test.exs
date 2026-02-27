defmodule ChatApp.Workers.LinkPreviewWorkerTest do
  use ChatApp.DataCase, async: true
  use Oban.Testing, repo: ChatApp.Repo

  alias ChatApp.Workers.LinkPreviewWorker

  describe "perform/1" do
    test "returns error for unreachable URLs" do
      args = %{
        "message_id" => 1,
        "channel_id" => 1,
        "url" => "https://unreachable.invalid/page"
      }

      assert {:error, _} = perform_job(LinkPreviewWorker, args)
    end
  end
end
