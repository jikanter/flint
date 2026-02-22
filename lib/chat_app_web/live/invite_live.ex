defmodule ChatAppWeb.InviteLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Chat

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    user = socket.assigns.current_scope.user

    case Chat.get_server_by_invite_code(code) do
      nil ->
        socket =
          socket
          |> put_flash(:error, "Invalid invite link.")
          |> push_navigate(to: ~p"/chat")

        {:ok, socket}

      server ->
        already_member = Chat.member?(user.id, server.id)
        is_banned = Chat.banned?(user.id, server.id)

        socket =
          socket
          |> assign(:server, server)
          |> assign(:already_member, already_member)
          |> assign(:is_banned, is_banned)

        {:ok, socket}
    end
  end

  @impl true
  def handle_event("accept_invite", _, socket) do
    user = socket.assigns.current_scope.user
    server = socket.assigns.server

    cond do
      Chat.banned?(user.id, server.id) ->
        {:noreply, put_flash(socket, :error, "You are banned from this server.")}

      Chat.member?(user.id, server.id) ->
        {:noreply, push_navigate(socket, to: ~p"/chat/servers/#{server.id}")}

      true ->
        case Chat.create_membership(server, user) do
          {:ok, _membership} ->
            socket =
              socket
              |> put_flash(:info, "Welcome to #{server.name}!")
              |> push_navigate(to: ~p"/chat/servers/#{server.id}")

            {:noreply, socket}

          {:error, _changeset} ->
            {:noreply, put_flash(socket, :error, "Could not join server.")}
        end
    end
  end
end
