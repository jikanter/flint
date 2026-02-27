defmodule ChatApp.Repo.Migrations.AddBadgesAndChannelFollows do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :badges, {:array, :string}, default: []
    end

    create table(:channel_follows) do
      add :channel_id, references(:channels, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:channel_follows, [:channel_id, :user_id])
  end
end
