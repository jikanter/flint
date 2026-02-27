defmodule ChatApp.Repo.Migrations.AddComponentsToMessages do
  use Ecto.Migration

  def change do
    alter table(:messages) do
      add :components, {:array, :map}, default: []
    end
  end
end
