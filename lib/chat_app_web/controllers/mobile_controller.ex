defmodule ChatAppWeb.MobileController do
  use ChatAppWeb, :controller

  alias ChatApp.Notifications

  @doc """
  Registers a mobile device token for push notifications.
  Called by the mobile bridge on app launch.
  """
  def register_device(conn, %{"token" => token, "platform" => platform} = params) do
    user = conn.assigns.current_user
    device_id = params["device_id"]

    case Notifications.register_device(user.id, token, platform, device_id) do
      {:ok, _device_token} ->
        json(conn, %{status: "ok"})

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> json(%{errors: translate_errors(changeset)})
    end
  end

  @doc """
  Removes a device token, typically called on logout.
  """
  def unregister_device(conn, %{"token" => token}) do
    Notifications.unregister_device(token)
    json(conn, %{status: "ok"})
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
