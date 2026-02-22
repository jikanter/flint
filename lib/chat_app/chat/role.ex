defmodule ChatApp.Chat.Role do
  use Ecto.Schema
  import Ecto.Changeset

  schema "roles" do
    field :name, :string
    field :color, :string, default: "#dcddde"
    field :permissions, :integer, default: 0
    field :position, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(role, attrs) do
    role
    |> cast(attrs, [:name, :color, :permissions, :position])
    |> validate_required([:name, :permissions, :position])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_format(:color, ~r/^#[0-9a-fA-F]{6}$/, message: "must be a hex color like #ff0000")
  end
end
