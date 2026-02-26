defmodule ChatApp.Repo.Migrations.CreateAuditLogs do
  use Ecto.Migration

  def change do
    create table(:audit_logs) do
      add :action, :string, null: false
      add :target_type, :string
      add :target_id, :integer
      add :metadata, :map, default: %{}
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :actor_id, references(:users, on_delete: :nilify_all)

      timestamps(updated_at: false, type: :utc_datetime)
    end

    create index(:audit_logs, [:server_id])
    create index(:audit_logs, ["server_id, inserted_at DESC"])
  end
end
