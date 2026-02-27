defmodule ChatApp.Chat.Sticker do
  use Ecto.Schema
  import Ecto.Changeset

  schema "stickers" do
    field :name, :string
    field :image_url, :string

    belongs_to :sticker_pack, ChatApp.Chat.StickerPack

    timestamps(type: :utc_datetime)
  end

  def changeset(sticker, attrs) do
    sticker
    |> cast(attrs, [:name, :image_url])
    |> validate_required([:name, :image_url])
    |> validate_length(:name, max: 50)
  end
end
