defmodule ChatApp.Repo.Migrations.AddBotFieldsToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :bot, :boolean, default: false, null: false
      add :bot_owner_id, references(:users, on_delete: :delete_all)
    end

    create index(:users, [:bot_owner_id])
  end
end
