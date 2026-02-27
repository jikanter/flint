defmodule ChatApp.Repo.Migrations.CreateCreatorTiersAndServerSubscriptions do
  use Ecto.Migration

  def change do
    create table(:creator_tiers) do
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :description, :text
      add :price_cents, :integer, null: false
      add :currency, :string, default: "usd", null: false
      add :stripe_price_id, :string
      add :position, :integer, default: 0, null: false
      add :active, :boolean, default: true, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:creator_tiers, [:server_id])

    create table(:server_subscriptions) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :creator_tier_id, references(:creator_tiers, on_delete: :nilify_all)
      add :stripe_subscription_id, :string
      add :status, :string, default: "active", null: false
      add :current_period_end, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:server_subscriptions, [:user_id])
    create index(:server_subscriptions, [:server_id])
    create unique_index(:server_subscriptions, [:user_id, :server_id])
  end
end
