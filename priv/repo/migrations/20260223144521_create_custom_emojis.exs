defmodule ChatApp.Repo.Migrations.CreateCustomEmojis do
  use Ecto.Migration

  def change do
    create table(:custom_emojis) do
      add :name, :string, null: false
      add :image_path, :string, null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :uploaded_by, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:custom_emojis, [:server_id])
    create unique_index(:custom_emojis, [:server_id, :name])
  end
end
