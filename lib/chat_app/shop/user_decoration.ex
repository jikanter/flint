defmodule ChatApp.Shop.UserDecoration do
  use Ecto.Schema
  import Ecto.Changeset

  schema "user_decorations" do
    belongs_to :user, ChatApp.Accounts.User
    belongs_to :avatar_decoration, ChatApp.Shop.AvatarDecoration

    timestamps(type: :utc_datetime)
  end

  def changeset(user_decoration, attrs) do
    user_decoration
    |> cast(attrs, [:user_id, :avatar_decoration_id])
    |> validate_required([:user_id, :avatar_decoration_id])
    |> unique_constraint([:user_id, :avatar_decoration_id])
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:avatar_decoration_id)
  end
end
