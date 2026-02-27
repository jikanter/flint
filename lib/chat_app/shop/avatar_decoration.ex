defmodule ChatApp.Shop.AvatarDecoration do
  use Ecto.Schema
  import Ecto.Changeset

  schema "avatar_decorations" do
    field :name, :string
    field :image_url, :string
    field :category, :string
    field :price_cents, :integer, default: 0
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  def changeset(decoration, attrs) do
    decoration
    |> cast(attrs, [:name, :image_url, :category, :price_cents, :active])
    |> validate_required([:name, :image_url])
    |> validate_length(:name, max: 100)
    |> validate_length(:category, max: 50)
    |> validate_number(:price_cents, greater_than_or_equal_to: 0)
  end
end
