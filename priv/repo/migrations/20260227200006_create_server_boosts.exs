defmodule ChatApp.Repo.Migrations.CreateServerBoosts do
  use Ecto.Migration

  def change do
    create table(:server_boosts) do
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:server_boosts, [:server_id, :user_id])

    alter table(:servers) do
      add :boost_count, :integer, default: 0, null: false
    end
  end
end
