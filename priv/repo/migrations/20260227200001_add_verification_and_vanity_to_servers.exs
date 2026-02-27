defmodule ChatApp.Repo.Migrations.AddVerificationAndVanityToServers do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :verification_level, :integer, default: 0, null: false
      add :vanity_slug, :string
    end

    create unique_index(:servers, [:vanity_slug])
  end
end
