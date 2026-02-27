defmodule ChatApp.Repo.Migrations.CreateServerDailyStats do
  use Ecto.Migration

  def change do
    create table(:server_daily_stats) do
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :date, :date, null: false
      add :member_count, :integer, default: 0, null: false
      add :messages_count, :integer, default: 0, null: false
      add :active_users, :integer, default: 0, null: false
      add :joins, :integer, default: 0, null: false
      add :leaves, :integer, default: 0, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:server_daily_stats, [:server_id, :date])
  end
end
