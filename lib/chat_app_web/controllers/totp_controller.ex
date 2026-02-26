defmodule ChatAppWeb.TotpController do
  use ChatAppWeb, :controller

  alias ChatApp.Accounts
  alias ChatAppWeb.UserAuth

  def challenge(conn, _params) do
    render(conn, :challenge, error: nil)
  end

  def verify(conn, %{"code" => code}) do
    user_id = get_session(conn, :totp_pending_user_id)

    if user_id do
      user = Accounts.get_user!(user_id)

      cond do
        Accounts.verify_totp(user, code) ->
          conn
          |> delete_session(:totp_pending_user_id)
          |> UserAuth.log_in_user(user, %{})

        Accounts.verify_backup_code(user, code) ->
          conn
          |> delete_session(:totp_pending_user_id)
          |> put_flash(:info, "Logged in using backup code. Consider regenerating your codes.")
          |> UserAuth.log_in_user(user, %{})

        true ->
          render(conn, :challenge, error: "Invalid code. Please try again.")
      end
    else
      conn
      |> put_flash(:error, "Session expired. Please log in again.")
      |> redirect(to: ~p"/users/log-in")
    end
  end
end
