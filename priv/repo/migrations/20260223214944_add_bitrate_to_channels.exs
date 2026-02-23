defmodule ChatApp.Repo.Migrations.AddBitrateToChannels do
  use Ecto.Migration

  def change do
    alter table(:channels) do
      add :bitrate, :integer, default: 64
    end
  end
end
