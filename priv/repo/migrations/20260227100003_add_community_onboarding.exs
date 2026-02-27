defmodule ChatApp.Repo.Migrations.AddCommunityOnboarding do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :welcome_config, :map, default: %{}
      add :rules_text, :text
      add :onboarding_config, :map, default: %{}
    end

    alter table(:memberships) do
      add :rules_accepted, :boolean, default: false
      add :rules_accepted_at, :utc_datetime
      add :onboarding_completed, :boolean, default: false
    end
  end
end
