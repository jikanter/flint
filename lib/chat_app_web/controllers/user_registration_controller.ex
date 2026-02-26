defmodule ChatAppWeb.UserRegistrationController do
  use ChatAppWeb, :controller

  alias ChatApp.Accounts
  alias ChatApp.Accounts.User

  def new(conn, _params) do
    changeset = Accounts.change_user_email(%User{})
    render(conn, :new, changeset: changeset)
  end

  def create(conn, %{"user" => user_params}) do
    # COPPA age gate
    case validate_age(user_params) do
      :ok ->
        case Accounts.register_user(user_params) do
          {:ok, user} ->
            # Encrypt DOB if provided
            if dob = parse_dob(user_params) do
              Accounts.encrypt_dob(user, dob)
            end

            {:ok, _} =
              Accounts.deliver_login_instructions(
                user,
                &url(~p"/users/log-in/#{&1}")
              )

            conn
            |> put_flash(
              :info,
              "An email was sent to #{user.email}, please access it to confirm your account."
            )
            |> redirect(to: ~p"/users/log-in")

          {:error, %Ecto.Changeset{} = changeset} ->
            render(conn, :new, changeset: changeset)
        end

      {:error, :underage} ->
        changeset =
          %User{}
          |> Accounts.change_user_email(user_params)
          |> Ecto.Changeset.add_error(
            :date_of_birth,
            "You must be at least 13 years old to register."
          )

        render(conn, :new, changeset: changeset)

      {:error, :missing_dob} ->
        # If DOB is not provided, allow registration (existing flow)
        case Accounts.register_user(user_params) do
          {:ok, user} ->
            {:ok, _} =
              Accounts.deliver_login_instructions(
                user,
                &url(~p"/users/log-in/#{&1}")
              )

            conn
            |> put_flash(
              :info,
              "An email was sent to #{user.email}, please access it to confirm your account."
            )
            |> redirect(to: ~p"/users/log-in")

          {:error, %Ecto.Changeset{} = changeset} ->
            render(conn, :new, changeset: changeset)
        end
    end
  end

  defp validate_age(params) do
    case parse_dob(params) do
      nil ->
        {:error, :missing_dob}

      %Date{} = dob ->
        age = ChatApp.Accounts.DobEncryption.age_from_dob(dob)
        if age >= 13, do: :ok, else: {:error, :underage}
    end
  end

  defp parse_dob(%{"date_of_birth" => dob_str}) when is_binary(dob_str) and dob_str != "" do
    case Date.from_iso8601(dob_str) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp parse_dob(_), do: nil
end
