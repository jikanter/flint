defmodule ChatApp.Billing.CreatorTier do
  use Ecto.Schema
  import Ecto.Changeset

  schema "creator_tiers" do
    field :name, :string
    field :description, :string
    field :price_cents, :integer
    field :currency, :string, default: "usd"
    field :stripe_price_id, :string
    field :position, :integer, default: 0
    field :active, :boolean, default: true

    belongs_to :server, ChatApp.Chat.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(tier, attrs) do
    tier
    |> cast(attrs, [
      :name,
      :description,
      :price_cents,
      :currency,
      :stripe_price_id,
      :position,
      :active,
      :server_id
    ])
    |> validate_required([:name, :price_cents, :server_id])
    |> validate_number(:price_cents, greater_than: 0)
    |> validate_length(:name, max: 100)
    |> foreign_key_constraint(:server_id)
  end
end
