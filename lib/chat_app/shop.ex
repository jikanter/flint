defmodule ChatApp.Shop do
  @moduledoc """
  Shop context for managing purchasable items, avatar decorations, and user purchases.
  """

  import Ecto.Query
  alias ChatApp.Repo

  alias ChatApp.Shop.{ShopItem, UserPurchase, AvatarDecoration, UserDecoration}

  ## Shop Items

  def list_shop_items do
    from(si in ShopItem, where: si.active == true, order_by: [asc: si.type, asc: si.name])
    |> Repo.all()
  end

  def get_shop_item!(id), do: Repo.get!(ShopItem, id)

  def create_shop_item(attrs) do
    %ShopItem{}
    |> ShopItem.changeset(attrs)
    |> Repo.insert()
  end

  ## Purchases

  def list_user_purchases(user_id) do
    from(up in UserPurchase,
      where: up.user_id == ^user_id,
      preload: [:shop_item],
      order_by: [desc: up.inserted_at]
    )
    |> Repo.all()
  end

  def create_purchase(user_id, shop_item_id, amount_cents, stripe_payment_intent_id \\ nil) do
    %UserPurchase{
      user_id: user_id,
      shop_item_id: shop_item_id,
      amount_cents: amount_cents,
      stripe_payment_intent_id: stripe_payment_intent_id
    }
    |> Repo.insert()
  end

  def user_owns_item?(user_id, shop_item_id) do
    from(up in UserPurchase,
      where: up.user_id == ^user_id and up.shop_item_id == ^shop_item_id
    )
    |> Repo.exists?()
  end

  ## Avatar Decorations

  def list_avatar_decorations do
    from(ad in AvatarDecoration,
      where: ad.active == true,
      order_by: [asc: ad.category, asc: ad.name]
    )
    |> Repo.all()
  end

  def get_avatar_decoration!(id), do: Repo.get!(AvatarDecoration, id)

  def user_decorations(user_id) do
    from(ud in UserDecoration,
      where: ud.user_id == ^user_id,
      preload: [:avatar_decoration]
    )
    |> Repo.all()
  end

  def grant_decoration(user_id, decoration_id) do
    %UserDecoration{user_id: user_id, avatar_decoration_id: decoration_id}
    |> Repo.insert(on_conflict: :nothing, conflict_target: [:user_id, :avatar_decoration_id])
  end

  def set_active_decoration(user, decoration_id) do
    user
    |> Ecto.Changeset.change(%{avatar_decoration_id: decoration_id})
    |> Repo.update()
  end
end
