defmodule ChatApp.Repo.Migrations.CreateOauthTables do
  use Ecto.Migration

  def change do
    create table(:oauth_applications) do
      add :name, :string, null: false
      add :client_id, :string, null: false
      add :client_secret_hash, :binary, null: false
      add :redirect_uris, {:array, :string}, null: false, default: []
      add :scopes, {:array, :string}, null: false, default: []
      add :owner_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:oauth_applications, [:client_id])
    create index(:oauth_applications, [:owner_id])

    create table(:oauth_authorization_codes) do
      add :code_hash, :binary, null: false
      add :scopes, {:array, :string}, null: false, default: []
      add :redirect_uri, :string, null: false
      add :expires_at, :utc_datetime, null: false
      add :used_at, :utc_datetime
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :application_id, references(:oauth_applications, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:oauth_authorization_codes, [:code_hash])

    create table(:oauth_access_tokens) do
      add :token_hash, :binary, null: false
      add :scopes, {:array, :string}, null: false, default: []
      add :expires_at, :utc_datetime, null: false
      add :revoked_at, :utc_datetime
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :application_id, references(:oauth_applications, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:oauth_access_tokens, [:token_hash])
    create index(:oauth_access_tokens, [:user_id])
  end
end
