defmodule ChatApp.Workers.EmailWorker do
  @moduledoc """
  Oban worker for sending emails asynchronously via Swoosh.
  """
  use Oban.Worker, queue: :mailers, max_attempts: 5

  import Swoosh.Email
  alias ChatApp.Mailer

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"to" => to, "subject" => subject, "text_body" => text_body}}) do
    email =
      new()
      |> to(to)
      |> from({"Flint", "noreply@flint.chat"})
      |> subject(subject)
      |> text_body(text_body)

    case Mailer.deliver(email) do
      {:ok, _} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
