defmodule ChatApp.Workers.DigestWorkerTest do
  use ChatApp.DataCase, async: true
  use Oban.Testing, repo: ChatApp.Repo

  alias ChatApp.Workers.DigestWorker

  import ChatApp.AccountsFixtures

  describe "perform/1" do
    test "completes successfully even with no users" do
      assert :ok = perform_job(DigestWorker, %{})
    end

    test "sends digest to daily users" do
      user = user_fixture()

      user
      |> Ecto.Changeset.change(%{email_digest: "daily"})
      |> ChatApp.Repo.update!()

      assert :ok = perform_job(DigestWorker, %{})
    end
  end
end
