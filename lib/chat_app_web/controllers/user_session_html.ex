defmodule ChatAppWeb.UserSessionHTML do
  use ChatAppWeb, :html

  embed_templates "user_session_html/*"

  defp local_mail_adapter? do
    Application.get_env(:chat_app, ChatApp.Mailer)[:adapter] == Swoosh.Adapters.Local
  end
end
