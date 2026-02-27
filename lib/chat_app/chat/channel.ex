defmodule ChatApp.Chat.Channel do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channels" do
    field :name, :string
    field :type, :string, default: "text"
    field :position, :integer, default: 0
    field :bitrate, :integer, default: 64
    field :nsfw, :boolean, default: false
    field :slowmode_seconds, :integer, default: 0

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :category, ChatApp.Chat.ChannelCategory
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  @slowmode_options [0, 5, 10, 30, 60, 120, 300, 600]

  def changeset(channel, attrs) do
    channel
    |> cast(attrs, [:name, :type, :position, :bitrate, :nsfw, :slowmode_seconds, :category_id])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_inclusion(:type, ~w(text voice forum announcement stage))
    |> validate_inclusion(:bitrate, [32, 64, 96, 128, 192, 256, 384])
    |> validate_inclusion(:slowmode_seconds, @slowmode_options)
  end

  def slowmode_options, do: @slowmode_options
end
