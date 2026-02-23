defmodule ChatApp.Chat.CustomEmoji do
  use Ecto.Schema
  import Ecto.Changeset

  schema "custom_emojis" do
    field :name, :string
    field :image_path, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :user, ChatApp.Accounts.User, foreign_key: :uploaded_by

    timestamps(type: :utc_datetime)
  end

  def changeset(emoji, attrs) do
    emoji
    |> cast(attrs, [:name, :image_path, :server_id, :uploaded_by])
    |> validate_required([:name, :image_path, :server_id])
    |> validate_format(:name, ~r/^[a-zA-Z0-9_]+$/,
      message: "only letters, numbers, and underscores"
    )
    |> validate_length(:name, min: 2, max: 32)
    |> unique_constraint([:server_id, :name])
  end
end
