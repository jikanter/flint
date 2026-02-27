defmodule ChatAppWeb.Api.WebhookController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat.Permissions
  alias ChatApp.Developers
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"server_id" => server_id}) do
    user = conn.assigns.current_user

    with {:ok, membership} <- require_membership(user, server_id),
         true <- Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      webhooks = Developers.list_webhooks(server_id)

      json(conn, %{
        data:
          Enum.map(webhooks, fn wh ->
            %{
              id: wh.id,
              url: wh.url,
              events: wh.events,
              active: wh.active,
              server_id: wh.server_id,
              inserted_at: wh.inserted_at
            }
          end)
      })
    else
      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})

      false ->
        conn |> put_status(403) |> json(%{error: "missing_permission", detail: "administrator"})
    end
  end

  def create(conn, %{"server_id" => server_id} = params) do
    user = conn.assigns.current_user

    with {:ok, membership} <- require_membership(user, server_id),
         true <- Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      case Developers.create_webhook(user, server_id, params) do
        {:ok, webhook} ->
          conn
          |> put_status(201)
          |> json(%{
            data: %{
              id: webhook.id,
              url: webhook.url,
              events: webhook.events,
              active: webhook.active,
              server_id: webhook.server_id,
              inserted_at: webhook.inserted_at
            }
          })

        {:error, changeset} ->
          conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
      end
    else
      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})

      false ->
        conn |> put_status(403) |> json(%{error: "missing_permission", detail: "administrator"})
    end
  end

  def delete(conn, %{"server_id" => server_id, "id" => webhook_id}) do
    user = conn.assigns.current_user

    with {:ok, membership} <- require_membership(user, server_id),
         true <- Permissions.has?(membership.role.permissions, Permissions.administrator()) do
      case Developers.delete_webhook(server_id, webhook_id) do
        {:ok, _} -> conn |> put_status(204) |> text("")
        {:error, :not_found} -> conn |> put_status(404) |> json(%{error: "not_found"})
      end
    else
      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})

      false ->
        conn |> put_status(403) |> json(%{error: "missing_permission", detail: "administrator"})
    end
  end
end
