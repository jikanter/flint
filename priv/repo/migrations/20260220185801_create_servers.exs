defmodule ChatApp.Repo.Migrations.CreateServers do
  use Ecto.Migration

  def change do
    create table(:servers) do
      add :name, :string, null: false
      add :icon_url, :string
      add :invite_code, :string, null: false
      add :owner_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:servers, [:invite_code])
    create index(:servers, [:owner_id])
  end
end
