defmodule ChatApp.Repo.Migrations.AddDmPolicyToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :dm_policy, :string, default: "everyone", null: false
    end
  end
end
