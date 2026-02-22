defmodule ChatApp.Repo.Migrations.CreateBans do
  use Ecto.Migration

  def change do
    create table(:bans) do
      add :reason, :string
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :banned_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:bans, [:user_id, :server_id])
    create index(:bans, [:server_id])
  end
end
