defmodule ChatApp.Accounts.UserNotifier do
  import Swoosh.Email

  alias ChatApp.Mailer
  alias ChatApp.Accounts.User

  # Delivers the email using the application mailer (synchronous — for magic links).
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"Flint", "noreply@flint.chat"})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Enqueues an email for async delivery via Oban.
  Use for non-critical emails like digests, notifications, etc.
  """
  def deliver_async(recipient, subject, body) do
    ChatApp.Workers.EmailWorker.new(%{
      to: recipient,
      subject: subject,
      text_body: body
    })
    |> Oban.insert()
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Update email instructions", """

    ==============================

    Hi #{user.email},

    You can change your email by visiting the URL below:

    #{url}

    If you didn't request this change, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to log in with a magic link.
  """
  def deliver_login_instructions(user, url) do
    case user do
      %User{confirmed_at: nil} -> deliver_confirmation_instructions(user, url)
      _ -> deliver_magic_link_instructions(user, url)
    end
  end

  defp deliver_magic_link_instructions(user, url) do
    deep_link_url = to_deep_link(url)

    deliver(user.email, "Log in instructions", """

    ==============================

    Hi #{user.email},

    You can log into your account by visiting the URL below:

    #{url}

    Using the Flint desktop app? Click here instead:

    #{deep_link_url}

    If you didn't request this email, please ignore this.

    ==============================
    """)
  end

  defp deliver_confirmation_instructions(user, url) do
    deep_link_url = to_deep_link(url)

    deliver(user.email, "Confirmation instructions", """

    ==============================

    Hi #{user.email},

    You can confirm your account by visiting the URL below:

    #{url}

    Using the Flint desktop app? Click here instead:

    #{deep_link_url}

    If you didn't create an account with us, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver ban appeal link email to a banned user.
  """
  def deliver_ban_appeal_link(user, server_name, appeal_url) do
    deliver_async(user.email, "You were banned from #{server_name}", """

    ==============================

    Hi #{user.username || user.email},

    You have been banned from #{server_name} on Flint.

    If you believe this was a mistake, you can submit an appeal:

    #{appeal_url}

    ==============================
    """)
  end

  defp to_deep_link(url) do
    path = URI.parse(url).path
    "flint://" <> String.trim_leading(path, "/")
  end
end
