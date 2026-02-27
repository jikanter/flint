defmodule ChatApp.Chat.StickerPack do
  use Ecto.Schema
  import Ecto.Changeset

  schema "sticker_packs" do
    field :name, :string
    field :description, :string
    field :cover_url, :string

    belongs_to :server, ChatApp.Chat.Server
    has_many :stickers, ChatApp.Chat.Sticker

    timestamps(type: :utc_datetime)
  end

  def changeset(pack, attrs) do
    pack
    |> cast(attrs, [:name, :description, :cover_url])
    |> validate_required([:name])
    |> validate_length(:name, max: 100)
    |> validate_length(:description, max: 500)
  end
end
