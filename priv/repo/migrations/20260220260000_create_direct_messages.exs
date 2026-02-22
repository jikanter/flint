defmodule ChatApp.Repo.Migrations.CreateDirectMessages do
  use Ecto.Migration

  def change do
    create table(:conversations) do
      add :type, :string, null: false, default: "dm"
      timestamps(type: :utc_datetime)
    end

    create table(:conversation_members) do
      add :conversation_id, references(:conversations, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:conversation_members, [:conversation_id, :user_id])
    create index(:conversation_members, [:user_id])

    alter table(:messages) do
      add :conversation_id, references(:conversations, on_delete: :delete_all)
    end

    create index(:messages, [:conversation_id])

    # Make channel_id nullable (DM messages have conversation_id instead)
    execute "ALTER TABLE messages ALTER COLUMN channel_id DROP NOT NULL",
            "ALTER TABLE messages ALTER COLUMN channel_id SET NOT NULL"
  end
end
