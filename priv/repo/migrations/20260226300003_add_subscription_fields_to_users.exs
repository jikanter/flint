defmodule ChatApp.Repo.Migrations.AddSubscriptionFieldsToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :stripe_customer_id, :string
      add :subscription_status, :string, default: "free", null: false
      add :subscription_plan, :string
      add :subscription_expires_at, :utc_datetime
      add :email_digest, :string, default: "weekly", null: false
    end

    create unique_index(:users, [:stripe_customer_id])
  end
end
