defmodule ChatApp.Repo.Migrations.CreateReports do
  use Ecto.Migration

  def change do
    create table(:reports) do
      add :reason, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "pending"
      add :resolution_note, :text
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :reporter_id, references(:users, on_delete: :nilify_all), null: false
      add :reported_user_id, references(:users, on_delete: :nilify_all), null: false
      add :message_id, references(:messages, on_delete: :nilify_all)
      add :reviewer_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:reports, [:server_id, :status])
  end
end
