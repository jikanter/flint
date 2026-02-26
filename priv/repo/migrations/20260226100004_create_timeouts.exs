defmodule ChatApp.Repo.Migrations.CreateTimeouts do
  use Ecto.Migration

  def change do
    create table(:timeouts) do
      add :reason, :string
      add :expires_at, :utc_datetime, null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :moderator_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:timeouts, [:server_id])
    create index(:timeouts, [:user_id, :server_id])
  end
end
