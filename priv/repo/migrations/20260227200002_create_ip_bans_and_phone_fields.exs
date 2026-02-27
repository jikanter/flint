defmodule ChatApp.Repo.Migrations.CreateIpBansAndPhoneFields do
  use Ecto.Migration

  def change do
    create table(:ip_bans) do
      add :ip_address, :string, null: false
      add :reason, :string
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :banned_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:ip_bans, [:server_id, :ip_address])

    alter table(:users_tokens) do
      add :login_ip, :string
    end

    alter table(:users) do
      add :phone_hash, :string
      add :phone_verified, :boolean, default: false, null: false
      add :fingerprint_hash, :string
    end

    create unique_index(:users, [:phone_hash])
  end
end
