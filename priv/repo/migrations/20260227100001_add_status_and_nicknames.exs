defmodule ChatApp.Repo.Migrations.AddStatusAndNicknames do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :status_text, :string, size: 128
      add :status_emoji, :string, size: 32
      add :status_expires_at, :utc_datetime
    end

    alter table(:memberships) do
      add :nickname, :string, size: 32
    end
  end
end
