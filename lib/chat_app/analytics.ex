defmodule ChatApp.Analytics do
  @moduledoc """
  Server analytics and insights — daily stats aggregation and querying.
  """
  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Analytics.ServerDailyStat

  @doc """
  Returns daily stats for a server within a date range, suitable for charting.
  """
  def growth_chart(server_id, days \\ 30) do
    since = Date.add(Date.utc_today(), -days)

    from(s in ServerDailyStat,
      where: s.server_id == ^server_id and s.date >= ^since,
      order_by: [asc: s.date],
      select: %{
        date: s.date,
        member_count: s.member_count,
        messages_count: s.messages_count,
        active_users: s.active_users
      }
    )
    |> Repo.all()
  end

  @doc """
  Returns aggregate engagement stats for a server over a period.
  """
  def engagement_stats(server_id, days \\ 30) do
    since = Date.add(Date.utc_today(), -days)

    from(s in ServerDailyStat,
      where: s.server_id == ^server_id and s.date >= ^since,
      select: %{
        total_messages: sum(s.messages_count),
        total_joins: sum(s.joins),
        total_leaves: sum(s.leaves),
        avg_active_users: avg(s.active_users)
      }
    )
    |> Repo.one()
  end

  @doc """
  Records or updates daily stats for a server.
  """
  def upsert_daily_stat(server_id, date, attrs) do
    attrs = Map.merge(attrs, %{server_id: server_id, date: date})

    %ServerDailyStat{}
    |> ServerDailyStat.changeset(attrs)
    |> Repo.insert(
      on_conflict:
        {:replace, [:member_count, :messages_count, :active_users, :joins, :leaves, :updated_at]},
      conflict_target: [:server_id, :date]
    )
  end
end
