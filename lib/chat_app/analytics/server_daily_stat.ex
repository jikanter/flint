defmodule ChatApp.Analytics.ServerDailyStat do
  use Ecto.Schema
  import Ecto.Changeset

  schema "server_daily_stats" do
    field :date, :date
    field :member_count, :integer, default: 0
    field :messages_count, :integer, default: 0
    field :active_users, :integer, default: 0
    field :joins, :integer, default: 0
    field :leaves, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(stat, attrs) do
    stat
    |> cast(attrs, [
      :server_id,
      :date,
      :member_count,
      :messages_count,
      :active_users,
      :joins,
      :leaves
    ])
    |> validate_required([:server_id, :date])
    |> unique_constraint([:server_id, :date])
  end
end
