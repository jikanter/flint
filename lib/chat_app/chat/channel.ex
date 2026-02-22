defmodule ChatApp.Chat.Channel do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channels" do
    field :name, :string
    field :type, :string, default: "text"
    field :position, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(channel, attrs) do
    channel
    |> cast(attrs, [:name, :type, :position])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_inclusion(:type, ~w(text voice))
  end
end
