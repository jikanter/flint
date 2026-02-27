defmodule ChatApp.Repo.Migrations.AddDiscoveryFieldsToServers do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :discoverable, :boolean, default: false, null: false
      add :category, :string
      add :description, :text
      add :member_count, :integer, default: 0, null: false
      add :banner_url, :string
    end

    create index(:servers, [:discoverable, :category])
    create index(:servers, [:member_count])
  end
end
