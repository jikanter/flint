defmodule ChatApp.Chat.Reaction do
  use Ecto.Schema
  import Ecto.Changeset

  schema "reactions" do
    field :emoji, :string

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(reaction, attrs) do
    reaction
    |> cast(attrs, [:emoji])
    |> validate_required([:emoji])
    |> validate_length(:emoji, max: 32)
  end
end
