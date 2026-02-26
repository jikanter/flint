defmodule ChatApp.Moderation do
  @moduledoc """
  The Moderation context — audit logging, timeouts, automod, reports, and raid detection.
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Moderation.{AuditLog, Timeout, AutomodRule, Automod, Report}
  alias ChatApp.Chat.Message

  ## Audit Logging

  @doc "Insert an audit log entry for a moderation action."
  def log_action(server_id, actor_id, action, opts \\ []) do
    %AuditLog{}
    |> AuditLog.changeset(%{
      server_id: server_id,
      actor_id: actor_id,
      action: action,
      target_type: Keyword.get(opts, :target_type),
      target_id: Keyword.get(opts, :target_id),
      metadata: Keyword.get(opts, :metadata, %{})
    })
    |> Repo.insert()
  end

  @doc "List audit logs for a server, with optional filters and pagination."
  def list_audit_logs(server_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)
    offset = Keyword.get(opts, :offset, 0)
    action = Keyword.get(opts, :action)
    actor_id = Keyword.get(opts, :actor_id)

    from(a in AuditLog,
      where: a.server_id == ^server_id,
      order_by: [desc: a.inserted_at, desc: a.id],
      limit: ^limit,
      offset: ^offset,
      preload: [:actor]
    )
    |> maybe_filter_action(action)
    |> maybe_filter_actor(actor_id)
    |> Repo.all()
  end

  ## Timeouts

  @timeout_durations %{
    "60s" => 60,
    "5m" => 300,
    "10m" => 600,
    "1h" => 3600,
    "1d" => 86400,
    "7d" => 604_800,
    "28d" => 2_419_200
  }

  def timeout_durations, do: @timeout_durations

  def timeout_user(server_id, user_id, moderator_id, duration_key, reason \\ nil) do
    seconds = Map.get(@timeout_durations, duration_key, 300)

    expires_at =
      DateTime.utc_now() |> DateTime.add(seconds, :second) |> DateTime.truncate(:second)

    # Remove existing timeout first
    remove_timeout(server_id, user_id)

    result =
      %Timeout{}
      |> Timeout.changeset(%{
        user_id: user_id,
        server_id: server_id,
        moderator_id: moderator_id,
        reason: reason,
        expires_at: expires_at
      })
      |> Repo.insert()

    case result do
      {:ok, timeout} ->
        log_action(server_id, moderator_id, "member_timed_out",
          target_type: "user",
          target_id: user_id,
          metadata: %{duration: duration_key, reason: reason}
        )

        {:ok, timeout}

      error ->
        error
    end
  end

  def remove_timeout(server_id, user_id) do
    from(t in Timeout,
      where: t.server_id == ^server_id and t.user_id == ^user_id
    )
    |> Repo.delete_all()
  end

  def timed_out?(server_id, user_id) do
    get_active_timeout(server_id, user_id) != nil
  end

  def get_active_timeout(server_id, user_id) do
    now = DateTime.utc_now()

    from(t in Timeout,
      where:
        t.server_id == ^server_id and
          t.user_id == ^user_id and
          t.expires_at > ^now,
      limit: 1
    )
    |> Repo.one()
  end

  ## AutoMod Rules

  def list_automod_rules(server_id) do
    from(r in AutomodRule,
      where: r.server_id == ^server_id,
      order_by: [asc: r.inserted_at]
    )
    |> Repo.all()
  end

  def create_automod_rule(attrs) do
    %AutomodRule{}
    |> AutomodRule.changeset(attrs)
    |> Repo.insert()
  end

  def update_automod_rule(%AutomodRule{} = rule, attrs) do
    rule
    |> AutomodRule.changeset(attrs)
    |> Repo.update()
  end

  def delete_automod_rule(%AutomodRule{} = rule) do
    Repo.delete(rule)
  end

  def get_automod_rule!(id), do: Repo.get!(AutomodRule, id)

  def toggle_automod_rule(%AutomodRule{} = rule) do
    rule
    |> Ecto.Changeset.change(%{enabled: !rule.enabled})
    |> Repo.update()
  end

  def check_automod(content, server_id) do
    rules = list_automod_rules(server_id)
    Automod.check_message(content, rules)
  end

  def test_automod_rule(pattern, type) do
    rule = %AutomodRule{pattern: pattern, type: type, action: "block", enabled: true}
    fn content -> Automod.check_message(content, [rule]) end
  end

  ## Reports

  def create_report(attrs) do
    %Report{}
    |> Report.changeset(attrs)
    |> Repo.insert()
  end

  def list_reports(server_id, opts \\ []) do
    status = Keyword.get(opts, :status)

    from(r in Report,
      where: r.server_id == ^server_id,
      order_by: [desc: r.inserted_at],
      preload: [:reporter, :reported_user, :reviewer]
    )
    |> maybe_filter_report_status(status)
    |> Repo.all()
  end

  defp maybe_filter_report_status(query, nil), do: query
  defp maybe_filter_report_status(query, status), do: where(query, [r], r.status == ^status)

  def resolve_report(report_id, reviewer_id, resolution) do
    report = Repo.get!(Report, report_id)

    report
    |> Report.changeset(%{
      status: resolution["status"] || "resolved",
      resolution_note: resolution["note"],
      reviewer_id: reviewer_id
    })
    |> Repo.update()
  end

  def pending_report_count(server_id) do
    from(r in Report, where: r.server_id == ^server_id and r.status == "pending")
    |> Repo.aggregate(:count)
  end

  ## Bulk Message Purge

  def purge_messages(channel_id, opts \\ []) do
    count = Keyword.get(opts, :count, 10)
    user_id = Keyword.get(opts, :user_id)

    query =
      from(m in Message,
        where: m.channel_id == ^channel_id,
        order_by: [desc: m.inserted_at],
        limit: ^count
      )

    query = if user_id, do: where(query, [m], m.user_id == ^user_id), else: query

    messages = Repo.all(query)
    message_ids = Enum.map(messages, & &1.id)

    {deleted, _} = Repo.delete_all(from(m in Message, where: m.id in ^message_ids))

    # Broadcast deletions
    for msg <- messages do
      Phoenix.PubSub.broadcast(
        ChatApp.PubSub,
        "channel:#{channel_id}",
        {:message_deleted, msg}
      )
    end

    {:ok, deleted}
  end

  ## Mention Spam Detection

  @max_mentions_per_message 5

  @doc """
  Check if a message contains too many mentions.
  Returns :ok or {:error, :mention_spam}.
  Pass `moderator: true` in opts to bypass.
  """
  def check_mentions(content, _user_id, _channel_id, opts \\ []) do
    if Keyword.get(opts, :moderator, false) do
      :ok
    else
      mention_count = count_mentions(content)

      if mention_count > @max_mentions_per_message do
        {:error, :mention_spam}
      else
        :ok
      end
    end
  end

  defp count_mentions(content) when is_binary(content) do
    Regex.scan(~r/@\w+/, content) |> length()
  end

  defp count_mentions(_), do: 0

  ## Raid Mode

  alias ChatApp.Chat.Server

  def activate_raid_mode(server_id) do
    server = Repo.get!(Server, server_id)

    server
    |> Ecto.Changeset.change(%{raid_mode_active: true})
    |> Repo.update()
    |> case do
      {:ok, server} ->
        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "server:#{server_id}:admin",
          :raid_mode_activated
        )

        log_action(server_id, nil, "raid_mode_activated")
        {:ok, server}

      error ->
        error
    end
  end

  def deactivate_raid_mode(server_id) do
    server = Repo.get!(Server, server_id)

    server
    |> Ecto.Changeset.change(%{raid_mode_active: false})
    |> Repo.update()
    |> case do
      {:ok, server} ->
        ChatApp.Moderation.RaidDetector.reset(server_id)

        Phoenix.PubSub.broadcast(
          ChatApp.PubSub,
          "server:#{server_id}:admin",
          :raid_mode_deactivated
        )

        log_action(server_id, nil, "raid_mode_deactivated")
        {:ok, server}

      error ->
        error
    end
  end

  ## Audit Log Helpers

  defp maybe_filter_action(query, nil), do: query
  defp maybe_filter_action(query, action), do: where(query, [a], a.action == ^action)

  defp maybe_filter_actor(query, nil), do: query
  defp maybe_filter_actor(query, actor_id), do: where(query, [a], a.actor_id == ^actor_id)
end
