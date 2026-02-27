defmodule ChatApp.Workers.EventReminderWorker do
  @moduledoc """
  Periodic worker that sends reminders for events starting in the next 15 minutes.
  Runs every 5 minutes via Oban cron.
  """
  use Oban.Worker, queue: :notifications

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Chat.{Event, EventRsvp}

  @impl Oban.Worker
  def perform(_job) do
    now = DateTime.utc_now()
    soon = DateTime.add(now, 900, :second)

    upcoming_events =
      from(e in Event,
        where: e.start_time > ^now and e.start_time <= ^soon,
        preload: [:server]
      )
      |> Repo.all()

    for event <- upcoming_events do
      rsvp_user_ids =
        from(r in EventRsvp,
          where: r.event_id == ^event.id and r.status in ["going", "maybe"],
          select: r.user_id
        )
        |> Repo.all()

      for user_id <- rsvp_user_ids do
        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "user:#{user_id}",
          {:event_reminder, event}
        )
      end
    end

    :ok
  end
end
