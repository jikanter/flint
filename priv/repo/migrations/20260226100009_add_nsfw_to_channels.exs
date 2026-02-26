defmodule ChatApp.Repo.Migrations.AddNsfwToChannels do
  use Ecto.Migration

  def change do
    alter table(:channels) do
      add :nsfw, :boolean, default: false, null: false
    end
  end
end
