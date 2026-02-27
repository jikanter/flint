defmodule ChatApp.Workers.PollExpiryWorker do
  @moduledoc """
  Periodic worker that broadcasts poll expiry events for expired polls.
  Runs every minute via Oban cron.
  """
  use Oban.Worker, queue: :default

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Chat.Poll

  @impl Oban.Worker
  def perform(_job) do
    now = DateTime.utc_now()

    expired_polls =
      from(p in Poll,
        where: not is_nil(p.expires_at) and p.expires_at <= ^now,
        preload: [message: :channel]
      )
      |> Repo.all()

    for poll <- expired_polls do
      if poll.message.channel_id do
        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "channel:#{poll.message.channel_id}",
          {:poll_expired, poll.id}
        )
      end
    end

    :ok
  end
end
