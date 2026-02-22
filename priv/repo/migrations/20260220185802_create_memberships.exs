defmodule ChatApp.Repo.Migrations.CreateMemberships do
  use Ecto.Migration

  def change do
    create table(:memberships) do
      add :role, :string, null: false, default: "member"
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:memberships, [:user_id, :server_id])
    create index(:memberships, [:server_id])
  end
end
