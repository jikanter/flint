defmodule ChatApp.Chat.Conversation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "conversations" do
    field :type, :string, default: "dm"

    has_many :conversation_members, ChatApp.Chat.ConversationMember
    has_many :users, through: [:conversation_members, :user]
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, [:type])
    |> validate_required([:type])
    |> validate_inclusion(:type, ["dm", "group_dm"])
  end
end
