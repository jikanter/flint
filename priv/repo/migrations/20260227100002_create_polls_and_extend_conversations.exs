defmodule ChatApp.Repo.Migrations.CreatePollsAndExtendConversations do
  use Ecto.Migration

  def change do
    create table(:polls) do
      add :question, :string, null: false, size: 500
      add :multiple_choice, :boolean, default: false
      add :expires_at, :utc_datetime
      add :message_id, references(:messages, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:polls, [:message_id], unique: true)

    create table(:poll_options) do
      add :text, :string, null: false, size: 200
      add :position, :integer, default: 0
      add :poll_id, references(:polls, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:poll_options, [:poll_id])

    create table(:poll_votes) do
      add :poll_id, references(:polls, on_delete: :delete_all), null: false
      add :poll_option_id, references(:poll_options, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:poll_votes, [:poll_id, :poll_option_id, :user_id])
    create index(:poll_votes, [:poll_option_id])

    alter table(:conversations) do
      add :name, :string, size: 100
      add :icon_url, :string
      add :owner_id, references(:users, on_delete: :nilify_all)
    end
  end
end
