defmodule ChatAppWeb.WebPushController do
  use ChatAppWeb, :controller

  alias ChatApp.Notifications

  def subscribe(conn, %{"subscription" => sub_params}) do
    user_id = conn.assigns.current_scope.user.id

    attrs = %{
      endpoint: sub_params["endpoint"],
      p256dh: get_in(sub_params, ["keys", "p256dh"]),
      auth: get_in(sub_params, ["keys", "auth"]),
      user_agent: get_req_header(conn, "user-agent") |> List.first()
    }

    case Notifications.register_web_push(user_id, attrs) do
      {:ok, _sub} ->
        json(conn, %{status: "ok"})

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: format_errors(changeset)})
    end
  end

  def unsubscribe(conn, %{"endpoint" => endpoint}) do
    case Notifications.unregister_web_push(endpoint) do
      {:ok, _count} ->
        json(conn, %{status: "ok"})
    end
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
