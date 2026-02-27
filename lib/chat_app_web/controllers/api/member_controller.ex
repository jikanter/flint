defmodule ChatAppWeb.Api.MemberController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat
  alias ChatApp.Chat.Permissions
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"server_id" => server_id}) do
    user = conn.assigns.current_user

    case require_membership(user, server_id) do
      {:ok, _membership} ->
        members = Chat.list_members(server_id)
        json(conn, %{data: Enum.map(members, &serialize_member/1)})

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  end

  def update(conn, %{"server_id" => server_id, "id" => member_id} = params) do
    user = conn.assigns.current_user

    case require_membership(user, server_id) do
      {:ok, actor_membership} ->
        perms = actor_membership.role.permissions

        if Permissions.has?(perms, Permissions.manage_members()) do
          target_membership = Chat.get_membership_by_id!(member_id)

          if target_membership.server_id != String.to_integer(server_id) do
            conn |> put_status(404) |> json(%{error: "not_found"})
          else
            role = Chat.get_role!(params["role_id"])

            case Chat.update_membership_role(target_membership, role) do
              {:ok, updated} ->
                json(conn, %{data: serialize_member(updated)})

              {:error, changeset} ->
                conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
            end
          end
        else
          conn
          |> put_status(403)
          |> json(%{error: "missing_permission", detail: "manage_members"})
        end

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end
end
