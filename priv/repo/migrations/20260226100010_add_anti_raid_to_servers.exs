defmodule ChatApp.Repo.Migrations.AddAntiRaidToServers do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :anti_raid_enabled, :boolean, default: false, null: false
      add :raid_mode_active, :boolean, default: false, null: false
    end
  end
end
