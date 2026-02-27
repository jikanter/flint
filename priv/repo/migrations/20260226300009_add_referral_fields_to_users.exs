defmodule ChatApp.Repo.Migrations.AddReferralFieldsToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :referral_code, :string
      add :referred_by_id, references(:users, on_delete: :nilify_all)
    end

    create unique_index(:users, [:referral_code])
    create index(:users, [:referred_by_id])

    create table(:referral_rewards) do
      add :referrer_id, references(:users, on_delete: :delete_all), null: false
      add :referred_id, references(:users, on_delete: :delete_all), null: false
      add :reward_type, :string, null: false
      add :status, :string, default: "pending", null: false
      add :granted_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:referral_rewards, [:referrer_id])
    create unique_index(:referral_rewards, [:referred_id])
  end
end
