defmodule ChatApp.Repo.Migrations.CreateStickersAndSoundboard do
  use Ecto.Migration

  def change do
    create table(:sticker_packs) do
      add :name, :string, null: false, size: 100
      add :description, :string, size: 500
      add :cover_url, :string
      add :server_id, references(:servers, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create index(:sticker_packs, [:server_id])

    create table(:stickers) do
      add :name, :string, null: false, size: 50
      add :image_url, :string, null: false
      add :sticker_pack_id, references(:sticker_packs, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:stickers, [:sticker_pack_id])

    create table(:soundboard_sounds) do
      add :name, :string, null: false, size: 50
      add :audio_url, :string, null: false
      add :emoji, :string, size: 32
      add :volume, :float, default: 1.0
      add :server_id, references(:servers, on_delete: :delete_all), null: false
      add :uploaded_by_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:soundboard_sounds, [:server_id])

    alter table(:messages) do
      add :sticker_id, references(:stickers, on_delete: :nilify_all)
    end
  end
end
