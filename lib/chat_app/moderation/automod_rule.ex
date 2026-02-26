defmodule ChatApp.Moderation.AutomodRule do
  use Ecto.Schema
  import Ecto.Changeset

  schema "automod_rules" do
    field :name, :string
    field :type, :string
    field :pattern, :string
    field :action, :string, default: "block"
    field :enabled, :boolean, default: true

    belongs_to :server, ChatApp.Chat.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(rule, attrs) do
    rule
    |> cast(attrs, [:name, :type, :pattern, :action, :enabled, :server_id])
    |> validate_required([:name, :type, :pattern, :server_id])
    |> validate_inclusion(:type, ~w(keyword regex))
    |> validate_inclusion(:action, ~w(block flag))
  end
end
