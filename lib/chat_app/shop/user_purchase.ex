defmodule ChatApp.Shop.UserPurchase do
  use Ecto.Schema
  import Ecto.Changeset

  schema "user_purchases" do
    field :amount_cents, :integer
    field :stripe_payment_intent_id, :string

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :shop_item, ChatApp.Shop.ShopItem

    timestamps(type: :utc_datetime)
  end

  def changeset(purchase, attrs) do
    purchase
    |> cast(attrs, [:user_id, :shop_item_id, :amount_cents, :stripe_payment_intent_id])
    |> validate_required([:user_id, :shop_item_id, :amount_cents])
    |> validate_number(:amount_cents, greater_than: 0)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:shop_item_id)
  end
end
