defmodule ChatApp.Repo.Migrations.CreateChannelOverrides do
  use Ecto.Migration

  def change do
    create table(:channel_overrides) do
      add :allow, :integer, default: 0, null: false
      add :deny, :integer, default: 0, null: false
      add :channel_id, references(:channels, on_delete: :delete_all), null: false
      add :role_id, references(:roles, on_delete: :delete_all)
      add :user_id, references(:users, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create index(:channel_overrides, [:channel_id])

    # Check constraint: exactly one of role_id or user_id must be set
    create constraint(:channel_overrides, :role_or_user_required,
             check:
               "(role_id IS NOT NULL AND user_id IS NULL) OR (role_id IS NULL AND user_id IS NOT NULL)"
           )
  end
end
