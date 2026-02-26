defmodule ChatApp.Repo.Migrations.CreateDeviceTokens do
  use Ecto.Migration

  def change do
    create table(:device_tokens) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :token, :string, null: false
      add :platform, :string, null: false
      add :device_id, :string
      add :last_seen_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:device_tokens, [:token])
    create index(:device_tokens, [:user_id])
    create index(:device_tokens, [:last_seen_at])
  end
end
