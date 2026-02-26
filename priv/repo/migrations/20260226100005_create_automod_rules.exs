defmodule ChatApp.Repo.Migrations.CreateAutomodRules do
  use Ecto.Migration

  def change do
    create table(:automod_rules) do
      add :name, :string, null: false
      add :type, :string, null: false
      add :pattern, :string, null: false
      add :action, :string, null: false, default: "block"
      add :enabled, :boolean, null: false, default: true
      add :server_id, references(:servers, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:automod_rules, [:server_id])
  end
end
