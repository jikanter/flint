defmodule ChatApp.Workers.DigestWorker do
  @moduledoc """
  Oban cron worker that sends email digests to users.
  Runs daily at 9 AM UTC. Sends daily digests to `email_digest: "daily"`,
  and weekly digests on Mondays to `email_digest: "weekly"`.
  """
  use Oban.Worker, queue: :mailers, max_attempts: 1

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Accounts.User
  alias ChatApp.Accounts.UserNotifier

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    today = Date.utc_today()
    day_of_week = Date.day_of_week(today)

    # Daily digest users
    daily_users = Repo.all(from u in User, where: u.email_digest == "daily")

    # Weekly digest users (Monday = 1)
    weekly_users =
      if day_of_week == 1 do
        Repo.all(from u in User, where: u.email_digest == "weekly")
      else
        []
      end

    users = daily_users ++ weekly_users

    for user <- users do
      send_digest(user)
    end

    :ok
  end

  defp send_digest(user) do
    # Build a simple digest of server activity
    servers = ChatApp.Chat.list_servers_for_user(user.id)

    if servers != [] do
      server_names = Enum.map_join(servers, ", ", & &1.name)

      UserNotifier.deliver_async(
        user.email,
        "Your Flint Digest",
        """
        Hi #{user.username || user.email},

        Here's what's happening in your servers: #{server_names}

        Log in to catch up: https://getflint.chat/chat

        To change digest settings, visit your profile settings.

        — The Flint Team
        """
      )
    end
  end
end
