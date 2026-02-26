defmodule ChatApp.Repo.Migrations.AddDobToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :encrypted_dob, :binary
      add :dob_provided, :boolean, default: false, null: false
    end
  end
end
