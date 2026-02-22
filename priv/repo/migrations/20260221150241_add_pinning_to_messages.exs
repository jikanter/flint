defmodule ChatApp.Repo.Migrations.AddPinningToMessages do
  use Ecto.Migration

  def change do
    alter table(:messages) do
      add :pinned_at, :utc_datetime
      add :pinned_by_id, references(:users, on_delete: :nilify_all)
    end

    create index(:messages, [:channel_id, :pinned_at],
             where: "pinned_at IS NOT NULL",
             name: :messages_channel_pinned_index
           )
  end
end
