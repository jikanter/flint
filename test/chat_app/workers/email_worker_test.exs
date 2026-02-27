defmodule ChatApp.Workers.EmailWorkerTest do
  use ChatApp.DataCase, async: true
  use Oban.Testing, repo: ChatApp.Repo

  import Swoosh.TestAssertions

  alias ChatApp.Workers.EmailWorker

  describe "perform/1" do
    test "delivers an email" do
      args = %{
        "to" => "user@example.com",
        "subject" => "Test Subject",
        "text_body" => "Hello, this is a test email."
      }

      assert :ok = perform_job(EmailWorker, args)

      assert_email_sent(
        to: [{"", "user@example.com"}],
        subject: "Test Subject"
      )
    end
  end
end
