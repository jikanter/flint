defmodule ChatApp.Repo.Migrations.AddInviteTrackingToMemberships do
  use Ecto.Migration

  def change do
    alter table(:memberships) do
      add :invited_by_id, references(:users, on_delete: :nilify_all)
      add :invite_source, :string
    end

    create index(:memberships, [:invited_by_id])
  end
end
