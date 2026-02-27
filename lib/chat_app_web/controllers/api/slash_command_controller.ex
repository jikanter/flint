defmodule ChatAppWeb.Api.SlashCommandController do
  use ChatAppWeb, :controller

  alias ChatApp.Developers
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"server_id" => server_id}) do
    user = conn.assigns.current_user

    case require_membership(user, server_id) do
      {:ok, _membership} ->
        commands = Developers.list_slash_commands(server_id)

        json(conn, %{
          data:
            Enum.map(commands, fn cmd ->
              %{
                id: cmd.id,
                name: cmd.name,
                description: cmd.description,
                options: cmd.options,
                bot_id: cmd.bot_id,
                server_id: cmd.server_id
              }
            end)
        })

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  end

  def create(conn, %{"server_id" => server_id} = params) do
    user = conn.assigns.current_user

    case Developers.create_slash_command(user, server_id, params) do
      {:ok, cmd} ->
        conn
        |> put_status(201)
        |> json(%{
          data: %{
            id: cmd.id,
            name: cmd.name,
            description: cmd.description,
            options: cmd.options,
            handler_url: cmd.handler_url,
            bot_id: cmd.bot_id,
            server_id: cmd.server_id
          }
        })

      {:error, :not_bot_owner} ->
        conn |> put_status(403) |> json(%{error: "must be bot owner"})

      {:error, changeset} ->
        conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
    end
  end

  def delete(conn, %{"server_id" => server_id, "id" => command_id}) do
    user = conn.assigns.current_user

    case Developers.delete_slash_command(user, server_id, command_id) do
      {:ok, _} -> conn |> put_status(204) |> text("")
      {:error, :not_found} -> conn |> put_status(404) |> json(%{error: "not_found"})
      {:error, :not_bot_owner} -> conn |> put_status(403) |> json(%{error: "must be bot owner"})
    end
  end
end
