defmodule ChatApp.Repo.Migrations.CreateMessageVersions do
  use Ecto.Migration

  def change do
    create table(:message_versions) do
      add :content, :text, null: false
      add :message_id, references(:messages, on_delete: :delete_all), null: false
      add :edited_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:message_versions, [:message_id])
  end
end
