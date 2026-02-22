defmodule ChatApp.Chat.ConversationMember do
  use Ecto.Schema
  import Ecto.Changeset

  schema "conversation_members" do
    belongs_to :conversation, ChatApp.Chat.Conversation
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(member, attrs) do
    member
    |> cast(attrs, [])
    |> validate_required([])
  end
end
