defmodule ChatApp.Repo.Migrations.AddCustomStatusToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :custom_status, :string
    end
  end
end
