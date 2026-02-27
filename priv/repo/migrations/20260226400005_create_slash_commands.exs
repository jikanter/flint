defmodule ChatApp.Repo.Migrations.CreateSlashCommands do
  use Ecto.Migration

  def change do
    create table(:slash_commands) do
      add :name, :string, null: false
      add :description, :string, null: false
      add :options, :map, default: %{}
      add :handler_url, :string, null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :bot_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:slash_commands, [:server_id, :name])
    create index(:slash_commands, [:bot_id])
  end
end
