defmodule ChatApp.Repo.Migrations.CreateLinkPreviews do
  use Ecto.Migration

  def change do
    create table(:link_previews) do
      add :url, :text, null: false
      add :title, :string
      add :description, :text
      add :image_url, :text
      add :message_id, references(:messages, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:link_previews, [:message_id])
    create unique_index(:link_previews, [:message_id, :url])
  end
end
