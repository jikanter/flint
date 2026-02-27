defmodule ChatApp.Repo.Migrations.CreateAppeals do
  use Ecto.Migration

  def change do
    create table(:appeals) do
      add :reason, :text, null: false
      add :status, :string, default: "pending", null: false
      add :resolution_note, :text
      add :ban_id, references(:bans, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :reviewer_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:appeals, [:ban_id])
    create index(:appeals, [:user_id])
    create index(:appeals, [:status])
  end
end
