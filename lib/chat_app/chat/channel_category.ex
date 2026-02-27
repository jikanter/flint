defmodule ChatApp.Chat.ChannelCategory do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_categories" do
    field :name, :string
    field :position, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server
    has_many :channels, ChatApp.Chat.Channel, foreign_key: :category_id

    timestamps(type: :utc_datetime)
  end

  def changeset(category, attrs) do
    category
    |> cast(attrs, [:name, :position])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 50)
  end
end
