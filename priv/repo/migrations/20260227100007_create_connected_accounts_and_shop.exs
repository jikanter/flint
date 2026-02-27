defmodule ChatApp.Repo.Migrations.CreateConnectedAccountsAndShop do
  use Ecto.Migration

  def change do
    create table(:connected_accounts) do
      add :provider, :string, null: false
      add :provider_uid, :string, null: false
      add :provider_username, :string
      add :access_token, :string
      add :refresh_token, :string
      add :token_expires_at, :utc_datetime
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:connected_accounts, [:provider, :user_id])
    create unique_index(:connected_accounts, [:provider, :provider_uid])

    create table(:avatar_decorations) do
      add :name, :string, null: false, size: 100
      add :image_url, :string, null: false
      add :category, :string, size: 50
      add :price_cents, :integer, default: 0
      add :active, :boolean, default: true

      timestamps(type: :utc_datetime)
    end

    create table(:user_decorations) do
      add :user_id, references(:users, on_delete: :delete_all), null: false

      add :avatar_decoration_id, references(:avatar_decorations, on_delete: :delete_all),
        null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:user_decorations, [:user_id, :avatar_decoration_id])

    create table(:shop_items) do
      add :name, :string, null: false, size: 200
      add :description, :text
      add :type, :string, null: false
      add :price_cents, :integer, null: false
      add :image_url, :string
      add :metadata, :map, default: %{}
      add :active, :boolean, default: true

      timestamps(type: :utc_datetime)
    end

    create table(:user_purchases) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :shop_item_id, references(:shop_items, on_delete: :restrict), null: false
      add :stripe_payment_intent_id, :string
      add :amount_cents, :integer, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:user_purchases, [:user_id])

    alter table(:users) do
      add :avatar_decoration_id, references(:avatar_decorations, on_delete: :nilify_all)
    end
  end
end
