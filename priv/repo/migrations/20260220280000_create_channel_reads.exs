defmodule ChatApp.Repo.Migrations.CreateChannelReads do
  use Ecto.Migration

  def change do
    create table(:channel_reads) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :channel_id, references(:channels, on_delete: :delete_all), null: false
      add :last_read_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:channel_reads, [:user_id, :channel_id])
    create index(:channel_reads, [:channel_id])
  end
end
