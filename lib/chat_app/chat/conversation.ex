defmodule ChatApp.Chat.Conversation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "conversations" do
    field :type, :string, default: "dm"
    field :name, :string
    field :icon_url, :string

    belongs_to :owner, ChatApp.Accounts.User
    has_many :conversation_members, ChatApp.Chat.ConversationMember
    has_many :users, through: [:conversation_members, :user]
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, [:type, :name, :icon_url, :owner_id])
    |> validate_required([:type])
    |> validate_inclusion(:type, ["dm", "group_dm"])
    |> validate_length(:name, max: 100)
  end
end
