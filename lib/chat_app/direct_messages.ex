defmodule ChatApp.DirectMessages do
  @moduledoc """
  Context for direct message conversations.
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Chat.{Conversation, ConversationMember, Message}

  ## Conversations

  def find_or_create_dm(user1_id, user2_id) do
    # Find existing DM between these two users
    case find_dm(user1_id, user2_id) do
      %Conversation{} = conv ->
        {:ok, conv}

      nil ->
        create_dm(user1_id, user2_id)
    end
  end

  defp find_dm(user1_id, user2_id) do
    from(c in Conversation,
      where: c.type == "dm",
      join: cm1 in ConversationMember,
      on: cm1.conversation_id == c.id and cm1.user_id == ^user1_id,
      join: cm2 in ConversationMember,
      on: cm2.conversation_id == c.id and cm2.user_id == ^user2_id
    )
    |> Repo.one()
  end

  defp create_dm(user1_id, user2_id) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(:conversation, %Conversation{type: "dm"})
    |> Ecto.Multi.insert(:member1, fn %{conversation: conv} ->
      %ConversationMember{conversation_id: conv.id, user_id: user1_id}
    end)
    |> Ecto.Multi.insert(:member2, fn %{conversation: conv} ->
      %ConversationMember{conversation_id: conv.id, user_id: user2_id}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{conversation: conv}} -> {:ok, conv}
      {:error, _, changeset, _} -> {:error, changeset}
    end
  end

  def get_conversation!(id) do
    Repo.get!(Conversation, id)
    |> Repo.preload(conversation_members: :user)
  end

  def list_conversations_for_user(user_id) do
    conversation_ids =
      from(cm in ConversationMember,
        where: cm.user_id == ^user_id,
        select: cm.conversation_id
      )

    from(c in Conversation,
      where: c.id in subquery(conversation_ids),
      preload: [conversation_members: :user],
      order_by: [desc: c.updated_at]
    )
    |> Repo.all()
    |> Enum.map(fn conv ->
      last_message =
        from(m in Message,
          where: m.conversation_id == ^conv.id,
          order_by: [desc: m.inserted_at],
          limit: 1,
          preload: [:user]
        )
        |> Repo.one()

      %{conversation: conv, last_message: last_message}
    end)
  end

  def other_user(conversation, current_user_id) do
    conversation.conversation_members
    |> Enum.find(fn cm -> cm.user_id != current_user_id end)
    |> case do
      nil -> nil
      cm -> cm.user
    end
  end

  ## Messages

  @dm_preloads [:user, reply_to: :user]

  def list_messages(conversation_id, limit \\ 50) do
    from(m in Message,
      where: m.conversation_id == ^conversation_id,
      order_by: [asc: m.inserted_at],
      limit: ^limit,
      preload: ^@dm_preloads
    )
    |> Repo.all()
  end

  def create_message(attrs, conversation, user) do
    %Message{}
    |> Message.changeset(attrs)
    |> Ecto.Changeset.put_change(:conversation_id, conversation.id)
    |> Ecto.Changeset.put_change(:user_id, user.id)
    |> Repo.insert()
    |> case do
      {:ok, message} ->
        # Touch conversation updated_at so it sorts to top
        conversation
        |> Ecto.Changeset.change(%{updated_at: DateTime.utc_now(:second)})
        |> Repo.update()

        {:ok, Repo.preload(message, @dm_preloads)}

      error ->
        error
    end
  end

  def member?(user_id, conversation_id) do
    from(cm in ConversationMember,
      where: cm.user_id == ^user_id and cm.conversation_id == ^conversation_id
    )
    |> Repo.exists?()
  end
end
