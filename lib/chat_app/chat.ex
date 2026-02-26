defmodule ChatApp.Chat do
  @moduledoc """
  The Chat context - servers, channels, memberships, messages, roles, and bans.
  """

  import Ecto.Query
  alias ChatApp.Repo

  alias ChatApp.Chat.{
    Server,
    Membership,
    Channel,
    Message,
    MessageVersion,
    Role,
    Permissions,
    Ban,
    Reaction,
    ChannelRead,
    LinkPreview,
    CustomEmoji
  }

  alias ChatApp.Moderation

  ## Servers

  def list_servers_for_user(user_id) do
    from(s in Server,
      join: m in Membership,
      on: m.server_id == s.id,
      where: m.user_id == ^user_id,
      order_by: [asc: s.inserted_at]
    )
    |> Repo.all()
  end

  def get_server!(id), do: Repo.get!(Server, id)

  def create_server(attrs, user) do
    invite_code = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)

    Ecto.Multi.new()
    |> Ecto.Multi.insert(:server, fn _ ->
      %Server{}
      |> Server.changeset(attrs)
      |> Ecto.Changeset.put_change(:invite_code, invite_code)
      |> Ecto.Changeset.put_change(:owner_id, user.id)
    end)
    |> Ecto.Multi.insert(:owner_role, fn %{server: server} ->
      %Role{
        name: "owner",
        color: "#E8613C",
        permissions: Permissions.defaults(:owner),
        position: 0,
        server_id: server.id
      }
    end)
    |> Ecto.Multi.insert(:admin_role, fn %{server: server} ->
      %Role{
        name: "admin",
        color: "#D4A574",
        permissions: Permissions.defaults(:admin),
        position: 1,
        server_id: server.id
      }
    end)
    |> Ecto.Multi.insert(:member_role, fn %{server: server} ->
      %Role{
        name: "member",
        color: "#F5EDE6",
        permissions: Permissions.defaults(:member),
        position: 2,
        server_id: server.id
      }
    end)
    |> Ecto.Multi.insert(:membership, fn %{server: server, owner_role: owner_role} ->
      %Membership{user_id: user.id, server_id: server.id, role_id: owner_role.id}
    end)
    |> Ecto.Multi.insert(:channel, fn %{server: server} ->
      %Channel{name: "general", type: "text", position: 0, server_id: server.id}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{server: server}} -> {:ok, server}
      {:error, :server, changeset, _} -> {:error, changeset}
    end
  end

  def update_server(%Server{} = server, attrs, actor_id \\ nil) do
    case server |> Server.changeset(attrs) |> Repo.update() do
      {:ok, _updated} = success ->
        if actor_id do
          Moderation.log_action(server.id, actor_id, "server_updated",
            target_type: "server",
            target_id: server.id,
            metadata: %{changes: Map.keys(attrs)}
          )
        end

        success

      error ->
        error
    end
  end

  def delete_server(%Server{} = server) do
    Repo.delete(server)
  end

  def regenerate_invite_code(%Server{} = server) do
    new_code = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)

    server
    |> Ecto.Changeset.change(%{invite_code: new_code})
    |> Repo.update()
  end

  def transfer_ownership(%Server{} = server, new_owner_membership, old_owner_membership) do
    owner_role = get_default_role(server.id, "owner")
    member_role = get_default_role(server.id, "member")

    Ecto.Multi.new()
    |> Ecto.Multi.update(
      :server,
      Ecto.Changeset.change(server, %{owner_id: new_owner_membership.user_id})
    )
    |> Ecto.Multi.update(
      :new_owner,
      Ecto.Changeset.change(new_owner_membership, %{role_id: owner_role.id})
    )
    |> Ecto.Multi.update(
      :old_owner,
      Ecto.Changeset.change(old_owner_membership, %{role_id: member_role.id})
    )
    |> Repo.transaction()
  end

  def get_server_by_invite_code(code) do
    Repo.get_by(Server, invite_code: code)
  end

  ## Roles

  def list_roles(server_id) do
    from(r in Role,
      where: r.server_id == ^server_id,
      order_by: [asc: r.position]
    )
    |> Repo.all()
  end

  def get_role!(id), do: Repo.get!(Role, id)

  def get_default_role(server_id, name \\ "member") do
    Repo.get_by(Role, server_id: server_id, name: name)
  end

  ## Memberships

  def create_membership(server, user) do
    # Check anti-raid mode
    if server.anti_raid_enabled and server.raid_mode_active do
      {:error, :raid_mode}
    else
      result = do_create_membership(server, user)

      # Check for raid after successful join
      with {:ok, _membership} <- result,
           true <- server.anti_raid_enabled,
           true <- Moderation.RaidDetector.record_join(server.id) do
        Moderation.activate_raid_mode(server.id)
      end

      result
    end
  end

  defp do_create_membership(server, user) do
    member_role = get_default_role(server.id, "member")

    %Membership{}
    |> Membership.changeset(%{role_id: member_role.id})
    |> Ecto.Changeset.put_change(:user_id, user.id)
    |> Ecto.Changeset.put_change(:server_id, server.id)
    |> Repo.insert()
  end

  def get_membership(user_id, server_id) do
    from(m in Membership,
      where: m.user_id == ^user_id and m.server_id == ^server_id,
      preload: [:role]
    )
    |> Repo.one()
  end

  def member?(user_id, server_id) do
    from(m in Membership, where: m.user_id == ^user_id and m.server_id == ^server_id)
    |> Repo.exists?()
  end

  def list_members(server_id) do
    from(m in Membership,
      where: m.server_id == ^server_id,
      preload: [:user, :role]
    )
    |> Repo.all()
  end

  @spec update_membership_role(%Membership{}, %Role{}) :: any()
  def update_membership_role(%Membership{} = membership, %Role{} = role) do
    membership
    |> Ecto.Changeset.change(%{role_id: role.id})
    |> Repo.update()
    |> case do
      {:ok, membership} -> {:ok, Repo.preload(membership, [:user, :role], force: true)}
      error -> error
    end
  end

  def delete_membership(%Membership{} = membership) do
    Repo.delete(membership)
  end

  ## Bans

  def ban_member(%Server{} = server, user_id, banned_by_id, reason \\ nil) do
    # Remove membership first, then create ban
    membership = get_membership(user_id, server.id)

    result =
      Ecto.Multi.new()
      |> Ecto.Multi.run(:delete_membership, fn _repo, _ ->
        if membership, do: Repo.delete(membership), else: {:ok, nil}
      end)
      |> Ecto.Multi.insert(:ban, fn _ ->
        %Ban{}
        |> Ban.changeset(%{reason: reason})
        |> Ecto.Changeset.put_change(:user_id, user_id)
        |> Ecto.Changeset.put_change(:server_id, server.id)
        |> Ecto.Changeset.put_change(:banned_by_id, banned_by_id)
      end)
      |> Repo.transaction()

    case result do
      {:ok, _} = success ->
        Moderation.log_action(server.id, banned_by_id, "member_banned",
          target_type: "user",
          target_id: user_id,
          metadata: %{reason: reason}
        )

        success

      error ->
        error
    end
  end

  def unban_member(server_id, user_id) do
    case Repo.get_by(Ban, server_id: server_id, user_id: user_id) do
      nil -> {:error, :not_found}
      ban -> Repo.delete(ban)
    end
  end

  def banned?(user_id, server_id) do
    from(b in Ban, where: b.user_id == ^user_id and b.server_id == ^server_id)
    |> Repo.exists?()
  end

  def list_bans(server_id) do
    from(b in Ban,
      where: b.server_id == ^server_id,
      preload: [:user, :banned_by]
    )
    |> Repo.all()
  end

  ## Channels

  def list_channels(server_id) do
    from(c in Channel,
      where: c.server_id == ^server_id,
      order_by: [asc: c.position, asc: c.inserted_at]
    )
    |> Repo.all()
  end

  def create_channel(attrs, server, actor_id \\ nil) do
    case %Channel{}
         |> Channel.changeset(attrs)
         |> Ecto.Changeset.put_change(:server_id, server.id)
         |> Repo.insert() do
      {:ok, channel} = success ->
        if actor_id do
          Moderation.log_action(server.id, actor_id, "channel_created",
            target_type: "channel",
            target_id: channel.id,
            metadata: %{name: channel.name}
          )
        end

        success

      error ->
        error
    end
  end

  def get_channel!(id), do: Repo.get!(Channel, id)

  def update_channel(%Channel{} = channel, attrs) do
    channel
    |> Channel.changeset(attrs)
    |> Repo.update()
  end

  def delete_channel(%Channel{} = channel, actor_id \\ nil) do
    case Repo.delete(channel) do
      {:ok, _} = success ->
        if actor_id do
          Moderation.log_action(channel.server_id, actor_id, "channel_deleted",
            target_type: "channel",
            target_id: channel.id,
            metadata: %{name: channel.name}
          )
        end

        success

      error ->
        error
    end
  end

  def move_channel(%Channel{} = channel, direction) when direction in [:up, :down] do
    siblings =
      from(c in Channel,
        where: c.server_id == ^channel.server_id and c.type == ^channel.type,
        order_by: [asc: c.position, asc: c.inserted_at]
      )
      |> Repo.all()

    idx = Enum.find_index(siblings, &(&1.id == channel.id))

    swap_idx =
      case direction do
        :up -> if(idx && idx > 0, do: idx - 1)
        :down -> if(idx && idx < length(siblings) - 1, do: idx + 1)
      end

    if swap_idx do
      other = Enum.at(siblings, swap_idx)

      Ecto.Multi.new()
      |> Ecto.Multi.update(:channel, Ecto.Changeset.change(channel, %{position: other.position}))
      |> Ecto.Multi.update(:other, Ecto.Changeset.change(other, %{position: channel.position}))
      |> Repo.transaction()
    else
      {:ok, channel}
    end
  end

  ## Messages

  @message_preloads [:user, :reactions, :link_previews, reply_to: :user]

  def list_messages(channel_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)
    before_id = Keyword.get(opts, :before_id, nil)

    query =
      from(m in Message,
        where: m.channel_id == ^channel_id,
        order_by: [desc: m.inserted_at, desc: m.id],
        limit: ^limit,
        preload: ^@message_preloads
      )

    query =
      if before_id do
        from(m in query, where: m.id < ^before_id)
      else
        query
      end

    query
    |> Repo.all()
    |> Enum.reverse()
  end

  def create_message(attrs, channel, user) do
    %Message{}
    |> Message.changeset(attrs)
    |> Ecto.Changeset.put_change(:channel_id, channel.id)
    |> Ecto.Changeset.put_change(:user_id, user.id)
    |> Repo.insert()
    |> case do
      {:ok, message} -> {:ok, Repo.preload(message, @message_preloads)}
      error -> error
    end
  end

  def get_message!(id), do: Repo.get!(Message, id) |> Repo.preload(@message_preloads)

  def update_message(%Message{} = message, attrs) do
    # Save current content as a version before editing
    if message.content && message.content != "" do
      %MessageVersion{}
      |> MessageVersion.changeset(%{
        content: message.content,
        edited_at: message.edited_at || message.inserted_at,
        message_id: message.id
      })
      |> Repo.insert()
    end

    message
    |> Message.changeset(attrs)
    |> Ecto.Changeset.put_change(:edited_at, DateTime.utc_now(:second))
    |> Repo.update()
    |> case do
      {:ok, message} -> {:ok, Repo.preload(message, @message_preloads)}
      error -> error
    end
  end

  def delete_message(%Message{} = message) do
    Repo.delete(message)
  end

  def delete_message(%Message{} = message, actor_id, server_id) do
    case Repo.delete(message) do
      {:ok, _} = success ->
        Moderation.log_action(server_id, actor_id, "message_deleted",
          target_type: "message",
          target_id: message.id,
          metadata: %{channel_id: message.channel_id}
        )

        success

      error ->
        error
    end
  end

  def list_message_versions(message_id) do
    from(v in MessageVersion,
      where: v.message_id == ^message_id,
      order_by: [desc: v.edited_at]
    )
    |> Repo.all()
  end

  def pin_message(%Message{} = message, user_id) do
    message
    |> Ecto.Changeset.change(%{pinned_at: DateTime.utc_now(:second), pinned_by_id: user_id})
    |> Repo.update()
    |> case do
      {:ok, message} -> {:ok, Repo.preload(message, @message_preloads)}
      error -> error
    end
  end

  def unpin_message(%Message{} = message) do
    message
    |> Ecto.Changeset.change(%{pinned_at: nil, pinned_by_id: nil})
    |> Repo.update()
    |> case do
      {:ok, message} -> {:ok, Repo.preload(message, @message_preloads)}
      error -> error
    end
  end

  def list_pinned_messages(channel_id) do
    from(m in Message,
      where: m.channel_id == ^channel_id and not is_nil(m.pinned_at),
      order_by: [desc: m.pinned_at],
      preload: ^@message_preloads
    )
    |> Repo.all()
  end

  def list_thread(message_id) do
    from(m in Message,
      where: m.reply_to_id == ^message_id,
      order_by: [asc: m.inserted_at],
      preload: ^@message_preloads
    )
    |> Repo.all()
  end

  def count_replies(message_ids) when is_list(message_ids) do
    from(m in Message,
      where: m.reply_to_id in ^message_ids,
      group_by: m.reply_to_id,
      select: {m.reply_to_id, count(m.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  ## Link Previews

  def create_link_preview(message_id, url, metadata) do
    %LinkPreview{}
    |> LinkPreview.changeset(%{
      message_id: message_id,
      url: url,
      title: metadata[:title],
      description: metadata[:description],
      image_url: metadata[:image_url]
    })
    |> Repo.insert(on_conflict: :nothing)
  end

  def get_link_previews(message_id) do
    from(lp in LinkPreview, where: lp.message_id == ^message_id)
    |> Repo.all()
  end

  def get_message(id) do
    case Repo.get(Message, id) do
      nil -> nil
      message -> Repo.preload(message, @message_preloads)
    end
  end

  ## Search

  def search_messages(server_id, query, opts \\ []) do
    channel_id = Keyword.get(opts, :channel_id)
    user_id = Keyword.get(opts, :user_id)
    from_date = Keyword.get(opts, :from_date)
    to_date = Keyword.get(opts, :to_date)
    limit = Keyword.get(opts, :limit, 25)
    search_term = "%#{sanitize_like(query)}%"

    base =
      from(m in Message,
        join: c in Channel,
        on: c.id == m.channel_id,
        where: c.server_id == ^server_id,
        where: ilike(m.content, ^search_term),
        order_by: [desc: m.inserted_at],
        limit: ^limit,
        preload: [:user, :reactions, :channel, reply_to: :user]
      )

    base
    |> maybe_filter_channel(channel_id)
    |> maybe_filter_user(user_id)
    |> maybe_filter_from_date(from_date)
    |> maybe_filter_to_date(to_date)
    |> Repo.all()
  end

  defp maybe_filter_channel(query, nil), do: query
  defp maybe_filter_channel(query, channel_id), do: where(query, [m], m.channel_id == ^channel_id)

  defp maybe_filter_user(query, nil), do: query
  defp maybe_filter_user(query, user_id), do: where(query, [m], m.user_id == ^user_id)

  defp maybe_filter_from_date(query, nil), do: query

  defp maybe_filter_from_date(query, %Date{} = date) do
    datetime = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
    where(query, [m], m.inserted_at >= ^datetime)
  end

  defp maybe_filter_to_date(query, nil), do: query

  defp maybe_filter_to_date(query, %Date{} = date) do
    datetime = DateTime.new!(date, ~T[23:59:59], "Etc/UTC")
    where(query, [m], m.inserted_at <= ^datetime)
  end

  defp sanitize_like(str) do
    str
    |> String.replace("\\", "\\\\")
    |> String.replace("%", "\\%")
    |> String.replace("_", "\\_")
  end

  ## Reactions

  def toggle_reaction(message_id, user_id, emoji) do
    result =
      case Repo.get_by(Reaction, message_id: message_id, user_id: user_id, emoji: emoji) do
        nil ->
          %Reaction{}
          |> Reaction.changeset(%{emoji: emoji})
          |> Ecto.Changeset.put_change(:message_id, message_id)
          |> Ecto.Changeset.put_change(:user_id, user_id)
          |> Repo.insert()

        existing ->
          Repo.delete(existing)
      end

    case result do
      {:ok, _} -> {:ok, get_message!(message_id)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  ## Unread Tracking

  def mark_channel_read(user_id, channel_id) do
    now = DateTime.utc_now(:second)

    case Repo.get_by(ChannelRead, user_id: user_id, channel_id: channel_id) do
      nil ->
        %ChannelRead{}
        |> ChannelRead.changeset(%{last_read_at: now})
        |> Ecto.Changeset.put_change(:user_id, user_id)
        |> Ecto.Changeset.put_change(:channel_id, channel_id)
        |> Repo.insert()

      existing ->
        existing
        |> ChannelRead.changeset(%{last_read_at: now})
        |> Repo.update()
    end
  end

  def unread_counts_for_server(user_id, server_id) do
    from(c in Channel,
      where: c.server_id == ^server_id and c.type == "text",
      left_join: cr in ChannelRead,
      on: cr.channel_id == c.id and cr.user_id == ^user_id,
      left_join: m in Message,
      on: m.channel_id == c.id and (is_nil(cr.last_read_at) or m.inserted_at > cr.last_read_at),
      group_by: c.id,
      select: {c.id, count(m.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  def mention_counts_for_server(user_id, server_id, username) do
    pattern = "%@#{sanitize_like(username)}%"

    from(c in Channel,
      where: c.server_id == ^server_id and c.type == "text",
      left_join: cr in ChannelRead,
      on: cr.channel_id == c.id and cr.user_id == ^user_id,
      left_join: m in Message,
      on:
        m.channel_id == c.id and
          (is_nil(cr.last_read_at) or m.inserted_at > cr.last_read_at) and
          ilike(m.content, ^pattern),
      group_by: c.id,
      select: {c.id, count(m.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  ## Custom Emoji

  def list_custom_emojis(server_id) do
    from(e in CustomEmoji,
      where: e.server_id == ^server_id,
      order_by: [asc: e.name]
    )
    |> Repo.all()
  end

  def create_custom_emoji(attrs) do
    %CustomEmoji{}
    |> CustomEmoji.changeset(attrs)
    |> Repo.insert()
  end

  def delete_custom_emoji(%CustomEmoji{} = emoji) do
    Repo.delete(emoji)
  end

  def get_custom_emoji!(id), do: Repo.get!(CustomEmoji, id)
end
