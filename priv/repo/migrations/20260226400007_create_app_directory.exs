defmodule ChatApp.Repo.Migrations.CreateAppDirectory do
  use Ecto.Migration

  def change do
    create table(:app_listings) do
      add :name, :string, null: false
      add :description, :string
      add :short_description, :string
      add :icon_url, :string
      add :category, :string
      add :verified, :boolean, default: false
      add :install_count, :integer, default: 0
      add :bot_id, references(:users, on_delete: :delete_all), null: false
      add :owner_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:app_listings, [:owner_id])
    create index(:app_listings, [:category])
    create unique_index(:app_listings, [:bot_id])

    create table(:app_installations) do
      add :app_listing_id, references(:app_listings, on_delete: :delete_all), null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :installed_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:app_installations, [:app_listing_id, :server_id])
    create index(:app_installations, [:server_id])
  end
end
