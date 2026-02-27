defmodule ChatApp.Repo.Migrations.CreateChannelNotificationSettings do
  use Ecto.Migration

  def change do
    create table(:channel_notification_settings) do
      add :level, :string, default: "all", null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :channel_id, references(:channels, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:channel_notification_settings, [:user_id, :channel_id])
  end
end
