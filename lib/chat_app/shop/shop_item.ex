defmodule ChatApp.Shop.ShopItem do
  use Ecto.Schema
  import Ecto.Changeset

  schema "shop_items" do
    field :name, :string
    field :description, :string
    field :type, :string
    field :price_cents, :integer
    field :image_url, :string
    field :metadata, :map, default: %{}
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  def changeset(item, attrs) do
    item
    |> cast(attrs, [:name, :description, :type, :price_cents, :image_url, :metadata, :active])
    |> validate_required([:name, :type, :price_cents])
    |> validate_length(:name, max: 200)
    |> validate_number(:price_cents, greater_than_or_equal_to: 0)
  end
end
