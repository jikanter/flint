defmodule ChatApp.Chat do
  @moduledoc """
  The Chat context - servers, channels, memberships, messages, roles, and bans.
  """

  import Ecto.Query
  alias ChatApp.Repo

  alias ChatApp.Chat.{
    Server,
    ServerBoost,
    Membership,
    Channel,
    ChannelCategory,
    ChannelOverride,
    Message,
    MessageVersion,
    Role,
    Permissions,
    Ban,
    IpBan,
    Reaction,
    ChannelRead,
    LinkPreview,
    CustomEmoji,
    ChannelNotificationSetting,
    ThreadRead,
    Poll,
    PollOption,
    PollVote,
    ForumPost,
    Event,
    EventRsvp,
    ChannelFollow,
    StickerPack,
    Sticker,
    SoundboardSound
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

  def get_server_by_vanity_slug(slug) do
    Repo.get_by(Server, vanity_slug: slug)
  end

  def set_vanity_slug(%Server{} = server, slug, owner) do
    if ChatApp.FeatureGate.pro?(owner) do
      server
      |> Server.changeset(%{vanity_slug: slug})
      |> Repo.update()
    else
      {:error, :upgrade_required}
    end
  end

  @verification_labels %{
    0 => "None",
    1 => "Verified Email",
    2 => "Account Age (5 min)",
    3 => "Member (10 min)",
    4 => "Phone Verified"
  }

  def verification_level_label(level), do: Map.get(@verification_labels, level, "Unknown")

  @doc """
  Checks if a user meets the server's verification level to post messages.
  Level 0: no restriction
  Level 1: must have confirmed email
  Level 2: account must be >5 minutes old
  Level 3: must be server member for >10 minutes
  Level 4: must have verified phone number
  """
  def can_post?(%Server{verification_level: 0}, _user), do: :ok

  def can_post?(%Server{verification_level: level}, user) when level >= 1 do
    cond do
      level >= 4 && !Map.get(user, :phone_verified, false) ->
        {:error, :verification_required, "Phone verification required to post in this server."}

      level >= 3 ->
        # Check member duration — needs membership inserted_at
        check_member_duration(user)

      level >= 2 ->
        account_age = DateTime.diff(DateTime.utc_now(), user.inserted_at, :second)

        if account_age >= 300 do
          :ok
        else
          {:error, :verification_required,
           "Your account must be at least 5 minutes old to post here."}
        end

      level >= 1 ->
        if user.confirmed_at do
          :ok
        else
          {:error, :verification_required, "You must verify your email to post in this server."}
        end
    end
  end

  defp check_member_duration(user) do
    # This will be called with membership info available from the caller
    # For now, default to checking account age as a fallback
    account_age = DateTime.diff(DateTime.utc_now(), user.inserted_at, :second)

    if account_age >= 600 do
      :ok
    else
      {:error, :verification_required,
       "You must be a member for at least 10 minutes to post here."}
    end
  end

  @doc """
  Checks verification with membership context for level 3 (member duration).
  """
  def can_post_with_membership?(%Server{verification_level: 0}, _user, _membership), do: :ok
  def can_post_with_membership?(%Server{} = server, user, nil), do: can_post?(server, user)

  def can_post_with_membership?(%Server{verification_level: level} = server, user, membership) do
    if level == 3 do
      member_duration = DateTime.diff(DateTime.utc_now(), membership.inserted_at, :second)

      if member_duration >= 600 do
        # Still check lower levels
        can_post?(%{server | verification_level: 2}, user)
      else
        {:error, :verification_required,
         "You must be a member for at least 10 minutes to post here."}
      end
    else
      can_post?(server, user)
    end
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

  def get_membership_by_id!(id) do
    Repo.get!(Membership, id) |> Repo.preload([:user, :role])
  end

  def member?(user_id, server_id) do
    from(m in Membership, where: m.user_id == ^user_id and m.server_id == ^server_id)
    |> Repo.exists?()
  end

  def list_members(server_id) do
    from(m in Membership,
      where: m.server_id == ^server_id,
      preload: [[user: :avatar_decoration], :role]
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

  def update_membership_nickname(%Membership{} = membership, nickname) do
    membership
    |> Membership.changeset(%{nickname: nickname})
    |> Repo.update()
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

  ## IP Bans

  def create_ip_ban(attrs, server_id, banned_by_id) do
    %IpBan{}
    |> IpBan.changeset(attrs)
    |> Ecto.Changeset.put_change(:server_id, server_id)
    |> Ecto.Changeset.put_change(:banned_by_id, banned_by_id)
    |> Repo.insert()
  end

  def delete_ip_ban(%IpBan{} = ip_ban), do: Repo.delete(ip_ban)

  def list_ip_bans(server_id) do
    from(ib in IpBan,
      where: ib.server_id == ^server_id,
      preload: [:banned_by],
      order_by: [desc: ib.inserted_at]
    )
    |> Repo.all()
  end

  def ip_banned?(server_id, ip_address) do
    from(ib in IpBan,
      where: ib.server_id == ^server_id and ib.ip_address == ^ip_address
    )
    |> Repo.exists?()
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

  @message_preloads [
    [user: :avatar_decoration],
    :reactions,
    :link_previews,
    reply_to: [user: :avatar_decoration]
  ]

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
      {:ok, message} ->
        message = Repo.preload(message, @message_preloads)

        ChatApp.Developers.dispatch_event(channel.server_id, "message.create", %{
          id: message.id,
          channel_id: channel.id,
          content: message.content,
          author_id: user.id
        })

        # Enqueue AI moderation if channel belongs to a server
        if channel.server_id do
          ChatApp.Workers.ModerationWorker.new(%{
            message_id: message.id,
            server_id: channel.server_id
          })
          |> Oban.insert()
        end

        {:ok, message}

      error ->
        error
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

    # Use full-text search with tsvector for better results
    {parsed_query, extra_filters} = parse_search_query(query)

    base =
      if parsed_query != "" do
        tsquery = to_tsquery_string(parsed_query)

        from(m in Message,
          join: c in Channel,
          on: c.id == m.channel_id,
          where: c.server_id == ^server_id,
          where: fragment("search_vector @@ to_tsquery('english', ?)", ^tsquery),
          order_by: [desc: m.inserted_at],
          limit: ^limit,
          preload: [
            [user: :avatar_decoration],
            :reactions,
            :channel,
            reply_to: [user: :avatar_decoration]
          ]
        )
      else
        # Fallback for very short queries or operator-only queries
        search_term = "%#{sanitize_like(query)}%"

        from(m in Message,
          join: c in Channel,
          on: c.id == m.channel_id,
          where: c.server_id == ^server_id,
          where: ilike(m.content, ^search_term),
          order_by: [desc: m.inserted_at],
          limit: ^limit,
          preload: [
            [user: :avatar_decoration],
            :reactions,
            :channel,
            reply_to: [user: :avatar_decoration]
          ]
        )
      end

    # Apply parsed operator filters
    channel_id = extra_filters[:channel_id] || channel_id
    user_id = extra_filters[:user_id] || user_id
    has_file = extra_filters[:has_file]
    has_link = extra_filters[:has_link]

    base
    |> maybe_filter_channel(channel_id)
    |> maybe_filter_user(user_id)
    |> maybe_filter_from_date(extra_filters[:from_date] || from_date)
    |> maybe_filter_to_date(extra_filters[:to_date] || to_date)
    |> maybe_filter_has_file(has_file)
    |> maybe_filter_has_link(has_link)
    |> Repo.all()
  end

  # Parse search operators: has:file, has:link, before:DATE, after:DATE
  defp parse_search_query(query) do
    filters = %{}

    # Extract has:file
    {query, filters} =
      if query =~ ~r/has:file/i do
        {String.replace(query, ~r/has:file/i, ""), Map.put(filters, :has_file, true)}
      else
        {query, filters}
      end

    # Extract has:link
    {query, filters} =
      if query =~ ~r/has:link/i do
        {String.replace(query, ~r/has:link/i, ""), Map.put(filters, :has_link, true)}
      else
        {query, filters}
      end

    # Extract before:DATE
    {query, filters} =
      case Regex.run(~r/before:(\d{4}-\d{2}-\d{2})/i, query) do
        [full, date_str] ->
          case Date.from_iso8601(date_str) do
            {:ok, date} -> {String.replace(query, full, ""), Map.put(filters, :to_date, date)}
            _ -> {query, filters}
          end

        _ ->
          {query, filters}
      end

    # Extract after:DATE
    {query, filters} =
      case Regex.run(~r/after:(\d{4}-\d{2}-\d{2})/i, query) do
        [full, date_str] ->
          case Date.from_iso8601(date_str) do
            {:ok, date} -> {String.replace(query, full, ""), Map.put(filters, :from_date, date)}
            _ -> {query, filters}
          end

        _ ->
          {query, filters}
      end

    {String.trim(query), filters}
  end

  # Convert user query to tsquery-compatible string
  defp to_tsquery_string(query) do
    query
    |> String.split(~r/\s+/, trim: true)
    |> Enum.map(fn word -> sanitize_tsquery(word) <> ":*" end)
    |> Enum.join(" & ")
  end

  defp sanitize_tsquery(str) do
    # Remove special tsquery characters
    String.replace(str, ~r/[&|!():*<>'"\\]/, "")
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

  defp maybe_filter_has_file(query, true), do: where(query, [m], not is_nil(m.attachment_url))
  defp maybe_filter_has_file(query, _), do: query

  defp maybe_filter_has_link(query, true), do: where(query, [m], ilike(m.content, "%http%"))
  defp maybe_filter_has_link(query, _), do: query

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

  @doc "Marks all text channels in a server as read for a user."
  def mark_server_read(user_id, server_id) do
    now = DateTime.utc_now(:second)

    channel_ids =
      from(c in Channel, where: c.server_id == ^server_id and c.type == "text", select: c.id)
      |> Repo.all()

    Enum.each(channel_ids, fn channel_id ->
      mark_channel_read(user_id, channel_id)
    end)

    {:ok, now}
  end

  @doc """
  Quick search across servers, channels, and DM conversations for the quick switcher.
  Returns a list of `%{type, id, name, server_name}` maps.
  """
  def quick_search(user_id, query) when is_binary(query) do
    pattern = "%#{sanitize_like(query)}%"

    # Search servers the user belongs to
    servers =
      from(s in Server,
        join: m in Membership,
        on: m.server_id == s.id and m.user_id == ^user_id,
        where: ilike(s.name, ^pattern),
        select: %{type: "server", id: s.id, name: s.name, extra: nil},
        limit: 5
      )
      |> Repo.all()

    # Search channels in user's servers
    channels =
      from(c in Channel,
        join: s in Server,
        on: s.id == c.server_id,
        join: m in Membership,
        on: m.server_id == s.id and m.user_id == ^user_id,
        where: ilike(c.name, ^pattern) and c.type == "text",
        select: %{type: "channel", id: c.id, name: c.name, extra: s.name},
        limit: 10
      )
      |> Repo.all()

    servers ++ channels
  end

  ## Channel Notification Settings

  @doc "Gets the notification level for a user on a specific channel."
  def get_notification_level(user_id, channel_id) do
    case Repo.get_by(ChannelNotificationSetting, user_id: user_id, channel_id: channel_id) do
      nil -> "all"
      setting -> setting.level
    end
  end

  @doc "Sets the notification level for a user on a specific channel."
  def set_notification_level(user_id, channel_id, level) do
    case Repo.get_by(ChannelNotificationSetting, user_id: user_id, channel_id: channel_id) do
      nil ->
        %ChannelNotificationSetting{}
        |> ChannelNotificationSetting.changeset(%{level: level})
        |> Ecto.Changeset.put_change(:user_id, user_id)
        |> Ecto.Changeset.put_change(:channel_id, channel_id)
        |> Repo.insert()

      existing ->
        existing
        |> ChannelNotificationSetting.changeset(%{level: level})
        |> Repo.update()
    end
  end

  @doc "Gets notification levels for all channels in a server for a user."
  def notification_levels_for_server(user_id, server_id) do
    from(ns in ChannelNotificationSetting,
      join: c in Channel,
      on: c.id == ns.channel_id,
      where: ns.user_id == ^user_id and c.server_id == ^server_id,
      select: {ns.channel_id, ns.level}
    )
    |> Repo.all()
    |> Map.new()
  end

  ## Thread Read Tracking

  @doc "Marks a thread (by parent message ID) as read for a user."
  def mark_thread_read(user_id, parent_message_id) do
    now = DateTime.utc_now(:second)

    case Repo.get_by(ThreadRead, user_id: user_id, parent_message_id: parent_message_id) do
      nil ->
        %ThreadRead{}
        |> ThreadRead.changeset(%{last_read_at: now})
        |> Ecto.Changeset.put_change(:user_id, user_id)
        |> Ecto.Changeset.put_change(:parent_message_id, parent_message_id)
        |> Repo.insert()

      existing ->
        existing
        |> ThreadRead.changeset(%{last_read_at: now})
        |> Repo.update()
    end
  end

  @doc "Gets unread reply counts for threads the user has participated in, in a channel."
  def thread_unread_counts(user_id, channel_id) do
    from(m in Message,
      where: m.channel_id == ^channel_id and not is_nil(m.reply_to_id),
      join: tr in ThreadRead,
      on: tr.parent_message_id == m.reply_to_id and tr.user_id == ^user_id,
      where: m.inserted_at > tr.last_read_at,
      group_by: m.reply_to_id,
      select: {m.reply_to_id, count(m.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  ## Slow Mode

  @doc "Checks if a user is on slow mode cooldown for a channel."
  def slowmode_remaining(channel, user_id) do
    if channel.slowmode_seconds > 0 do
      last_msg =
        from(m in Message,
          where: m.channel_id == ^channel.id and m.user_id == ^user_id,
          order_by: [desc: m.inserted_at],
          limit: 1,
          select: m.inserted_at
        )
        |> Repo.one()

      case last_msg do
        nil ->
          0

        sent_at ->
          elapsed = DateTime.diff(DateTime.utc_now(), sent_at, :second)
          max(channel.slowmode_seconds - elapsed, 0)
      end
    else
      0
    end
  end

  ## Channel Categories

  def list_categories(server_id) do
    from(cat in ChannelCategory,
      where: cat.server_id == ^server_id,
      order_by: [asc: cat.position, asc: cat.inserted_at]
    )
    |> Repo.all()
  end

  def create_category(attrs, server_id) do
    %ChannelCategory{}
    |> ChannelCategory.changeset(attrs)
    |> Ecto.Changeset.put_change(:server_id, server_id)
    |> Repo.insert()
  end

  def update_category(%ChannelCategory{} = category, attrs) do
    category
    |> ChannelCategory.changeset(attrs)
    |> Repo.update()
  end

  def delete_category(%ChannelCategory{} = category) do
    # Unset category_id on channels before deleting
    from(c in Channel, where: c.category_id == ^category.id)
    |> Repo.update_all(set: [category_id: nil])

    Repo.delete(category)
  end

  def channels_grouped_by_category(server_id) do
    categories = list_categories(server_id)
    channels = list_channels(server_id)

    # Group channels by category_id (nil = uncategorized)
    grouped = Enum.group_by(channels, & &1.category_id)
    uncategorized = Map.get(grouped, nil, [])

    category_groups =
      Enum.map(categories, fn cat ->
        {cat, Map.get(grouped, cat.id, [])}
      end)

    {uncategorized, category_groups}
  end

  ## Channel Permission Overrides

  def list_channel_overrides(channel_id) do
    from(o in ChannelOverride,
      where: o.channel_id == ^channel_id,
      preload: [:role, :user]
    )
    |> Repo.all()
  end

  def create_channel_override(attrs) do
    %ChannelOverride{}
    |> ChannelOverride.changeset(attrs)
    |> Repo.insert()
  end

  def update_channel_override(%ChannelOverride{} = override, attrs) do
    override
    |> ChannelOverride.changeset(attrs)
    |> Repo.update()
  end

  def delete_channel_override(%ChannelOverride{} = override) do
    Repo.delete(override)
  end

  def get_channel_overrides_for_user(channel_id, user_id, role_id) do
    from(o in ChannelOverride,
      where:
        o.channel_id == ^channel_id and
          (o.user_id == ^user_id or o.role_id == ^role_id),
      order_by: [asc: :inserted_at]
    )
    |> Repo.all()
  end

  def effective_channel_permissions(user_id, server_id, channel_id) do
    membership = get_membership(user_id, server_id)

    if membership do
      role_perms = membership.role.permissions
      overrides = get_channel_overrides_for_user(channel_id, user_id, membership.role_id)
      Permissions.effective_permissions(role_perms, overrides)
    else
      0
    end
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

  ## Server Discovery

  @doc """
  Lists discoverable servers, optionally filtered by category and search query.
  """
  def list_discoverable_servers(opts \\ []) do
    category = Keyword.get(opts, :category)
    search = Keyword.get(opts, :search)
    limit = Keyword.get(opts, :limit, 50)

    query =
      from(s in Server,
        where: s.discoverable == true,
        order_by: [desc: s.member_count],
        limit: ^limit
      )

    query =
      if category do
        from(s in query, where: s.category == ^category)
      else
        query
      end

    query =
      if search && search != "" do
        search_term = "%#{search}%"
        from(s in query, where: ilike(s.name, ^search_term) or ilike(s.description, ^search_term))
      else
        query
      end

    Repo.all(query)
  end

  @doc """
  Updates the member count for a server (call on join/leave).
  """
  def update_member_count(server_id) do
    count = Repo.aggregate(from(m in Membership, where: m.server_id == ^server_id), :count)

    from(s in Server, where: s.id == ^server_id)
    |> Repo.update_all(set: [member_count: count])

    count
  end

  ## Invite Tracking

  @doc """
  Returns invite statistics for a server.
  """
  def invite_stats(server_id) do
    from(m in Membership,
      where: m.server_id == ^server_id and not is_nil(m.invite_source),
      group_by: m.invite_source,
      select: {m.invite_source, count(m.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Returns the top inviters for a server.
  """
  def invite_leaderboard(server_id, limit \\ 10) do
    from(m in Membership,
      where: m.server_id == ^server_id and not is_nil(m.invited_by_id),
      group_by: m.invited_by_id,
      order_by: [desc: count(m.id)],
      select: {m.invited_by_id, count(m.id)},
      limit: ^limit
    )
    |> Repo.all()
  end

  ## Polls

  def create_poll(message, attrs, options_texts) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(:poll, fn _ ->
      %Poll{}
      |> Poll.changeset(attrs)
      |> Ecto.Changeset.put_change(:message_id, message.id)
    end)
    |> Ecto.Multi.run(:options, fn repo, %{poll: poll} ->
      options =
        options_texts
        |> Enum.with_index()
        |> Enum.map(fn {text, idx} ->
          %PollOption{}
          |> PollOption.changeset(%{text: text, position: idx})
          |> Ecto.Changeset.put_change(:poll_id, poll.id)
          |> repo.insert!()
        end)

      {:ok, options}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{poll: poll}} -> {:ok, Repo.preload(poll, :options)}
      {:error, _, changeset, _} -> {:error, changeset}
    end
  end

  def get_poll(message_id) do
    from(p in Poll,
      where: p.message_id == ^message_id,
      preload: [options: :votes]
    )
    |> Repo.one()
  end

  def vote_on_poll(poll_id, option_id, user_id) do
    poll = Repo.get!(Poll, poll_id) |> Repo.preload(:options)

    # Check if poll is expired
    if poll.expires_at && DateTime.compare(DateTime.utc_now(), poll.expires_at) == :gt do
      {:error, :poll_expired}
    else
      if poll.multiple_choice do
        # Toggle vote for multi-choice
        toggle_poll_vote(poll_id, option_id, user_id)
      else
        # Single choice: remove existing vote, add new one
        Ecto.Multi.new()
        |> Ecto.Multi.delete_all(:remove_old, fn _ ->
          from(v in PollVote, where: v.poll_id == ^poll_id and v.user_id == ^user_id)
        end)
        |> Ecto.Multi.insert(:vote, %PollVote{
          poll_id: poll_id,
          poll_option_id: option_id,
          user_id: user_id
        })
        |> Repo.transaction()
        |> case do
          {:ok, _} -> :ok
          {:error, _, changeset, _} -> {:error, changeset}
        end
      end
    end
  end

  defp toggle_poll_vote(poll_id, option_id, user_id) do
    existing =
      Repo.get_by(PollVote,
        poll_id: poll_id,
        poll_option_id: option_id,
        user_id: user_id
      )

    if existing do
      Repo.delete(existing)
      :ok
    else
      %PollVote{poll_id: poll_id, poll_option_id: option_id, user_id: user_id}
      |> Repo.insert()
      |> case do
        {:ok, _} -> :ok
        {:error, changeset} -> {:error, changeset}
      end
    end
  end

  ## Forum Posts

  def list_forum_posts(channel_id) do
    from(fp in ForumPost,
      where: fp.channel_id == ^channel_id,
      order_by: [desc: fp.pinned, desc: fp.inserted_at],
      preload: [:user]
    )
    |> Repo.all()
    |> Enum.map(fn post ->
      reply_count =
        from(m in Message, where: m.forum_post_id == ^post.id, select: count())
        |> Repo.one()

      last_activity =
        from(m in Message,
          where: m.forum_post_id == ^post.id,
          order_by: [desc: m.inserted_at],
          limit: 1,
          select: m.inserted_at
        )
        |> Repo.one()

      %{post: post, reply_count: reply_count, last_activity: last_activity || post.inserted_at}
    end)
  end

  def create_forum_post(attrs, channel, user) do
    %ForumPost{}
    |> ForumPost.changeset(attrs)
    |> Ecto.Changeset.put_change(:channel_id, channel.id)
    |> Ecto.Changeset.put_change(:user_id, user.id)
    |> Repo.insert()
  end

  def get_forum_post!(id) do
    Repo.get!(ForumPost, id)
    |> Repo.preload(:user)
  end

  def list_forum_post_messages(post_id, limit \\ 50) do
    from(m in Message,
      where: m.forum_post_id == ^post_id,
      order_by: [asc: m.inserted_at],
      limit: ^limit,
      preload: [
        [user: :avatar_decoration],
        :reactions,
        :link_previews,
        reply_to: [user: :avatar_decoration]
      ]
    )
    |> Repo.all()
  end

  def create_forum_message(attrs, post, user) do
    %Message{}
    |> Message.changeset(attrs)
    |> Ecto.Changeset.put_change(:forum_post_id, post.id)
    |> Ecto.Changeset.put_change(:channel_id, post.channel_id)
    |> Ecto.Changeset.put_change(:user_id, user.id)
    |> Repo.insert()
    |> case do
      {:ok, message} ->
        {:ok,
         Repo.preload(message, [
           [user: :avatar_decoration],
           :reactions,
           :link_previews,
           reply_to: [user: :avatar_decoration]
         ])}

      error ->
        error
    end
  end

  ## Events

  def list_events(server_id) do
    from(e in Event,
      where: e.server_id == ^server_id,
      order_by: [asc: e.start_time],
      preload: [:created_by, :channel, :rsvps]
    )
    |> Repo.all()
  end

  def list_upcoming_events(server_id) do
    now = DateTime.utc_now()

    from(e in Event,
      where: e.server_id == ^server_id and e.start_time > ^now,
      order_by: [asc: e.start_time],
      preload: [:created_by, :channel, :rsvps]
    )
    |> Repo.all()
  end

  def get_event!(id) do
    Repo.get!(Event, id)
    |> Repo.preload([:created_by, :channel, rsvps: :user])
  end

  def create_event(attrs, server, user) do
    %Event{}
    |> Event.changeset(attrs)
    |> Ecto.Changeset.put_change(:server_id, server.id)
    |> Ecto.Changeset.put_change(:created_by_id, user.id)
    |> Repo.insert()
    |> case do
      {:ok, event} -> {:ok, Repo.preload(event, [:created_by, :channel, :rsvps])}
      error -> error
    end
  end

  def update_event(%Event{} = event, attrs) do
    event
    |> Event.changeset(attrs)
    |> Repo.update()
  end

  def delete_event(%Event{} = event) do
    Repo.delete(event)
  end

  def rsvp_event(event_id, user_id, status) do
    case Repo.get_by(EventRsvp, event_id: event_id, user_id: user_id) do
      nil ->
        %EventRsvp{}
        |> EventRsvp.changeset(%{event_id: event_id, user_id: user_id, status: status})
        |> Repo.insert()

      existing ->
        existing
        |> EventRsvp.changeset(%{status: status})
        |> Repo.update()
    end
  end

  ## Channel Follows

  def follow_channel(channel_id, user_id) do
    %ChannelFollow{}
    |> ChannelFollow.changeset(%{channel_id: channel_id, user_id: user_id})
    |> Repo.insert()
  end

  def unfollow_channel(channel_id, user_id) do
    case Repo.get_by(ChannelFollow, channel_id: channel_id, user_id: user_id) do
      nil -> {:error, :not_found}
      follow -> Repo.delete(follow)
    end
  end

  def following_channel?(channel_id, user_id) do
    from(cf in ChannelFollow,
      where: cf.channel_id == ^channel_id and cf.user_id == ^user_id
    )
    |> Repo.exists?()
  end

  def channel_follower_ids(channel_id) do
    from(cf in ChannelFollow,
      where: cf.channel_id == ^channel_id,
      select: cf.user_id
    )
    |> Repo.all()
  end

  def publish_announcement(channel, message) do
    if channel.type == "announcement" do
      follower_ids = channel_follower_ids(channel.id)

      for user_id <- follower_ids do
        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "user:#{user_id}",
          {:announcement, channel, message}
        )
      end
    end

    :ok
  end

  ## Stickers

  def list_sticker_packs(server_id) do
    from(sp in StickerPack,
      where: sp.server_id == ^server_id or is_nil(sp.server_id),
      preload: [:stickers],
      order_by: [asc: sp.name]
    )
    |> Repo.all()
  end

  def create_sticker_pack(attrs, server_id) do
    %StickerPack{}
    |> StickerPack.changeset(attrs)
    |> Ecto.Changeset.put_change(:server_id, server_id)
    |> Repo.insert()
  end

  def create_sticker(attrs, pack_id) do
    %Sticker{}
    |> Sticker.changeset(attrs)
    |> Ecto.Changeset.put_change(:sticker_pack_id, pack_id)
    |> Repo.insert()
  end

  def delete_sticker(%Sticker{} = sticker), do: Repo.delete(sticker)

  def get_sticker!(id), do: Repo.get!(Sticker, id)

  ## Soundboard

  def list_soundboard_sounds(server_id) do
    from(s in SoundboardSound,
      where: s.server_id == ^server_id,
      order_by: [asc: s.name],
      preload: [:uploaded_by]
    )
    |> Repo.all()
  end

  def create_soundboard_sound(attrs, server, user) do
    %SoundboardSound{}
    |> SoundboardSound.changeset(attrs)
    |> Ecto.Changeset.put_change(:server_id, server.id)
    |> Ecto.Changeset.put_change(:uploaded_by_id, user.id)
    |> Repo.insert()
  end

  def delete_soundboard_sound(%SoundboardSound{} = sound), do: Repo.delete(sound)

  def get_soundboard_sound!(id), do: Repo.get!(SoundboardSound, id)

  ## Server Boosting

  @doc "Calculates boost level from count: 0=L0, 2=L1, 7=L2, 14=L3."
  def boost_level(boost_count) do
    cond do
      boost_count >= 14 -> 3
      boost_count >= 7 -> 2
      boost_count >= 2 -> 1
      true -> 0
    end
  end

  def boost_server(%Server{} = server, user) do
    if ChatApp.FeatureGate.pro?(user) do
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:boost, fn _ ->
        %ServerBoost{}
        |> ServerBoost.changeset(%{})
        |> Ecto.Changeset.put_change(:server_id, server.id)
        |> Ecto.Changeset.put_change(:user_id, user.id)
      end)
      |> Ecto.Multi.update(:server, fn _ ->
        Ecto.Changeset.change(server, %{boost_count: server.boost_count + 1})
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{server: updated_server}} -> {:ok, updated_server}
        {:error, :boost, changeset, _} -> {:error, changeset}
        {:error, _, changeset, _} -> {:error, changeset}
      end
    else
      {:error, :upgrade_required}
    end
  end

  def unboost_server(%Server{} = server, user_id) do
    case Repo.get_by(ServerBoost, server_id: server.id, user_id: user_id) do
      nil ->
        {:error, :not_found}

      boost ->
        Ecto.Multi.new()
        |> Ecto.Multi.delete(:boost, boost)
        |> Ecto.Multi.update(:server, fn _ ->
          Ecto.Changeset.change(server, %{boost_count: max(server.boost_count - 1, 0)})
        end)
        |> Repo.transaction()
        |> case do
          {:ok, %{server: updated_server}} -> {:ok, updated_server}
          {:error, _, changeset, _} -> {:error, changeset}
        end
    end
  end

  def user_boosted?(server_id, user_id) do
    from(b in ServerBoost, where: b.server_id == ^server_id and b.user_id == ^user_id)
    |> Repo.exists?()
  end

  def list_boosters(server_id) do
    from(b in ServerBoost,
      where: b.server_id == ^server_id,
      preload: [:user],
      order_by: [asc: b.inserted_at]
    )
    |> Repo.all()
  end
end
