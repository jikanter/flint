defmodule ChatApp.Repo.Migrations.CreateThreadReads do
  use Ecto.Migration

  def change do
    create table(:thread_reads) do
      add :last_read_at, :utc_datetime, null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :parent_message_id, references(:messages, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:thread_reads, [:user_id, :parent_message_id])
  end
end
