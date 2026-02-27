defmodule ChatApp.Repo.Migrations.AddSlowmodeToChannels do
  use Ecto.Migration

  def change do
    alter table(:channels) do
      add :slowmode_seconds, :integer, default: 0, null: false
    end
  end
end
