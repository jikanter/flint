defmodule ChatAppWeb.DeveloperPortalLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Developers

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    {:ok,
     socket
     |> assign(:tab, "tokens")
     |> assign(:tokens, Developers.list_api_tokens(user))
     |> assign(:bots, Developers.list_bots(user))
     |> assign(:oauth_apps, Developers.list_oauth_applications(user))
     |> assign(:new_token, nil)
     |> assign(:new_client_secret, nil)
     |> assign(:token_form, to_form(%{"name" => "", "scopes" => "read"}))
     |> assign(:bot_form, to_form(%{"username" => ""}))
     |> assign(:oauth_form, to_form(%{"name" => "", "redirect_uris" => ""}))}
  end

  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    {:noreply, assign(socket, :tab, tab)}
  end

  def handle_event("create_token", %{"name" => name, "scopes" => scopes_str}, socket) do
    user = socket.assigns.current_scope.user
    scopes = String.split(scopes_str, ",") |> Enum.map(&String.trim/1)

    case Developers.create_api_token(user, %{name: name, scopes: scopes}) do
      {:ok, encoded_token, _api_token} ->
        {:noreply,
         socket
         |> assign(:new_token, encoded_token)
         |> assign(:tokens, Developers.list_api_tokens(user))
         |> put_flash(:info, "Token created. Copy it now — you won't see it again.")}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to create token")}
    end
  end

  def handle_event("revoke_token", %{"id" => token_id}, socket) do
    user = socket.assigns.current_scope.user

    case Developers.revoke_api_token(user, String.to_integer(token_id)) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:tokens, Developers.list_api_tokens(user))
         |> put_flash(:info, "Token revoked")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to revoke token")}
    end
  end

  def handle_event("create_bot", %{"username" => username}, socket) do
    user = socket.assigns.current_scope.user

    case Developers.create_bot(user, %{"username" => username}) do
      {:ok, _bot} ->
        {:noreply,
         socket
         |> assign(:bots, Developers.list_bots(user))
         |> put_flash(:info, "Bot created")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to create bot")}
    end
  end

  def handle_event("delete_bot", %{"id" => bot_id}, socket) do
    user = socket.assigns.current_scope.user

    case Developers.delete_bot(user, String.to_integer(bot_id)) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:bots, Developers.list_bots(user))
         |> put_flash(:info, "Bot deleted")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to delete bot")}
    end
  end

  def handle_event(
        "create_oauth_app",
        %{"name" => name, "redirect_uris" => uris_str},
        socket
      ) do
    user = socket.assigns.current_scope.user
    uris = String.split(uris_str, "\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    case Developers.create_oauth_application(user, %{"name" => name, "redirect_uris" => uris}) do
      {:ok, client_secret, _app} ->
        {:noreply,
         socket
         |> assign(:new_client_secret, client_secret)
         |> assign(:oauth_apps, Developers.list_oauth_applications(user))
         |> put_flash(:info, "OAuth app created. Copy the client secret now.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to create OAuth app")}
    end
  end

  def handle_event("dismiss_token", _, socket) do
    {:noreply, assign(socket, :new_token, nil)}
  end

  def handle_event("dismiss_secret", _, socket) do
    {:noreply, assign(socket, :new_client_secret, nil)}
  end
end
