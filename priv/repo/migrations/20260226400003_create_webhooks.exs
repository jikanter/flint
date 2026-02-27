defmodule ChatApp.Repo.Migrations.CreateWebhooks do
  use Ecto.Migration

  def change do
    create table(:webhooks) do
      add :url, :string, null: false
      add :secret, :binary, null: false
      add :events, {:array, :string}, null: false, default: []
      add :active, :boolean, default: true, null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :creator_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:webhooks, [:server_id])
    create index(:webhooks, [:creator_id])
  end
end
