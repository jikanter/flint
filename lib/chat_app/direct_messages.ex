defmodule ChatApp.DirectMessages do
  @moduledoc """
  Context for direct message conversations.
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.{Accounts, Chat}
  alias ChatApp.Chat.{Conversation, ConversationMember, Message}

  ## Conversations

  def find_or_create_dm(user1_id, user2_id) do
    # Check blocks in both directions
    if Accounts.blocked?(user1_id, user2_id) or Accounts.blocked?(user2_id, user1_id) do
      {:error, :blocked}
    else
      # Check DM policy of target user
      case check_dm_policy(user1_id, user2_id) do
        :ok ->
          case find_dm(user1_id, user2_id) do
            %Conversation{} = conv -> {:ok, conv}
            nil -> create_dm(user1_id, user2_id)
          end

        {:error, _} = error ->
          error
      end
    end
  end

  defp check_dm_policy(sender_id, receiver_id) do
    receiver = Accounts.get_user!(receiver_id)

    case receiver.dm_policy do
      "everyone" ->
        :ok

      "server_members" ->
        if shares_server?(sender_id, receiver_id), do: :ok, else: {:error, :dm_policy_denied}

      "nobody" ->
        {:error, :dm_policy_denied}
    end
  end

  defp shares_server?(user1_id, user2_id) do
    from(m1 in Chat.Membership,
      join: m2 in Chat.Membership,
      on: m1.server_id == m2.server_id,
      where: m1.user_id == ^user1_id and m2.user_id == ^user2_id
    )
    |> Repo.exists?()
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

  ## Group DMs

  def create_group_dm(owner_id, member_ids, name \\ nil) do
    all_member_ids = Enum.uniq([owner_id | member_ids])

    if length(all_member_ids) < 2 or length(all_member_ids) > 10 do
      {:error, :invalid_group_size}
    else
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:conversation, %Conversation{
        type: "group_dm",
        name: name,
        owner_id: owner_id
      })
      |> Ecto.Multi.run(:members, fn repo, %{conversation: conv} ->
        members =
          Enum.map(all_member_ids, fn uid ->
            %ConversationMember{conversation_id: conv.id, user_id: uid}
            |> repo.insert!()
          end)

        {:ok, members}
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{conversation: conv}} -> {:ok, Repo.preload(conv, conversation_members: :user)}
        {:error, _, changeset, _} -> {:error, changeset}
      end
    end
  end

  def update_group_dm(conversation, attrs) do
    conversation
    |> Conversation.changeset(attrs)
    |> Repo.update()
  end

  def add_group_member(conversation, user_id) do
    member_count = length(conversation.conversation_members)

    if member_count >= 10 do
      {:error, :group_full}
    else
      %ConversationMember{conversation_id: conversation.id, user_id: user_id}
      |> Repo.insert()
    end
  end

  def remove_group_member(conversation, user_id) do
    case Repo.get_by(ConversationMember, conversation_id: conversation.id, user_id: user_id) do
      nil -> {:error, :not_found}
      member -> Repo.delete(member)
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
    # Check if either party has blocked the other
    conversation = Repo.preload(conversation, conversation_members: :user)
    other = other_user(conversation, user.id)

    if other && (Accounts.blocked?(user.id, other.id) || Accounts.blocked?(other.id, user.id)) do
      {:error, :blocked}
    else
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
  end

  def member?(user_id, conversation_id) do
    from(cm in ConversationMember,
      where: cm.user_id == ^user_id and cm.conversation_id == ^conversation_id
    )
    |> Repo.exists?()
  end
end
