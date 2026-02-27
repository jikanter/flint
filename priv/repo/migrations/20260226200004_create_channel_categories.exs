defmodule ChatApp.Repo.Migrations.CreateChannelCategories do
  use Ecto.Migration

  def change do
    create table(:channel_categories) do
      add :name, :string, null: false
      add :position, :integer, default: 0, null: false
      add :server_id, references(:servers, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:channel_categories, [:server_id])

    alter table(:channels) do
      add :category_id, references(:channel_categories, on_delete: :nilify_all)
    end
  end
end
