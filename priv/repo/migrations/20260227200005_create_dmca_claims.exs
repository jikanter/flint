defmodule ChatApp.Repo.Migrations.CreateDmcaClaims do
  use Ecto.Migration

  def change do
    create table(:dmca_claims) do
      add :claimant_name, :string, null: false
      add :claimant_email, :string, null: false
      add :content_url, :string, null: false
      add :description, :text, null: false
      add :status, :string, default: "pending", null: false
      add :resolution_note, :text
      add :counter_notification, :text
      add :reviewed_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:dmca_claims, [:status])
  end
end
