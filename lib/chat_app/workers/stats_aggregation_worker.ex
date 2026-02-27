defmodule ChatApp.Workers.StatsAggregationWorker do
  @moduledoc """
  Nightly Oban cron worker that aggregates daily stats per server.
  """
  use Oban.Worker, queue: :default, max_attempts: 1

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Chat.{Server, Membership, Message}
  alias ChatApp.Analytics

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    yesterday = Date.add(Date.utc_today(), -1)
    start_of_day = DateTime.new!(yesterday, ~T[00:00:00], "Etc/UTC")
    end_of_day = DateTime.new!(yesterday, ~T[23:59:59], "Etc/UTC")

    server_ids = Repo.all(from s in Server, select: s.id)

    for server_id <- server_ids do
      member_count =
        Repo.aggregate(from(m in Membership, where: m.server_id == ^server_id), :count)

      messages_count =
        Repo.aggregate(
          from(m in Message,
            join: c in assoc(m, :channel),
            where: c.server_id == ^server_id,
            where: m.inserted_at >= ^start_of_day and m.inserted_at <= ^end_of_day
          ),
          :count
        )

      active_users =
        Repo.aggregate(
          from(m in Message,
            join: c in assoc(m, :channel),
            where: c.server_id == ^server_id,
            where: m.inserted_at >= ^start_of_day and m.inserted_at <= ^end_of_day,
            select: count(m.user_id, :distinct)
          ),
          :count
        )

      joins =
        Repo.aggregate(
          from(m in Membership,
            where: m.server_id == ^server_id,
            where: m.inserted_at >= ^start_of_day and m.inserted_at <= ^end_of_day
          ),
          :count
        )

      Analytics.upsert_daily_stat(server_id, yesterday, %{
        member_count: member_count,
        messages_count: messages_count,
        active_users: active_users,
        joins: joins,
        leaves: 0
      })
    end

    # Also reconcile member counts
    for server_id <- server_ids do
      ChatApp.Chat.update_member_count(server_id)
    end

    :ok
  end
end
