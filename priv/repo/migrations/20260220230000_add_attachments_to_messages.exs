defmodule ChatApp.Repo.Migrations.AddAttachmentsToMessages do
  use Ecto.Migration

  def change do
    alter table(:messages) do
      add :attachment_url, :string
      add :attachment_filename, :string
      add :attachment_content_type, :string
    end
  end
end
