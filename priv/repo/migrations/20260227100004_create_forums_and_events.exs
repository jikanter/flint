defmodule ChatApp.Repo.Migrations.CreateForumsAndEvents do
  use Ecto.Migration

  def change do
    create table(:forum_posts) do
      add :title, :string, null: false, size: 200
      add :pinned, :boolean, default: false
      add :locked, :boolean, default: false
      add :channel_id, references(:channels, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:forum_posts, [:channel_id])
    create index(:forum_posts, [:user_id])

    alter table(:messages) do
      add :forum_post_id, references(:forum_posts, on_delete: :delete_all)
    end

    create index(:messages, [:forum_post_id])

    create table(:events) do
      add :title, :string, null: false, size: 200
      add :description, :text
      add :start_time, :utc_datetime, null: false
      add :end_time, :utc_datetime
      add :location, :string, size: 200
      add :image_url, :string
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :channel_id, references(:channels, on_delete: :nilify_all)
      add :created_by_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:events, [:server_id])
    create index(:events, [:start_time])

    create table(:event_rsvps) do
      add :status, :string, null: false
      add :event_id, references(:events, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:event_rsvps, [:event_id, :user_id])
  end
end
