defmodule ChatApp.Repo.Migrations.AddModerationSensitivityToServers do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :moderation_sensitivity, :float, default: 0.7, null: false
    end
  end
end
