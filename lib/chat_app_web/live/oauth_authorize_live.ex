defmodule ChatAppWeb.OauthAuthorizeLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Developers

  def mount(_params, _session, socket) do
    {:ok, assign(socket, app: nil, scopes: [], redirect_uri: nil, state: nil, error: nil)}
  end

  def handle_params(params, _uri, socket) do
    client_id = params["client_id"]
    redirect_uri = params["redirect_uri"]
    scopes = String.split(params["scope"] || "read", " ")
    state = params["state"]

    case Developers.get_oauth_application_by_client_id(client_id) do
      nil ->
        {:noreply, assign(socket, error: "Unknown application")}

      app ->
        if redirect_uri in app.redirect_uris do
          {:noreply,
           assign(socket,
             app: app,
             scopes: scopes,
             redirect_uri: redirect_uri,
             state: state,
             error: nil
           )}
        else
          {:noreply, assign(socket, error: "Invalid redirect URI")}
        end
    end
  end

  def handle_event("authorize", _params, socket) do
    user = socket.assigns.current_scope.user
    app = socket.assigns.app
    scopes = socket.assigns.scopes
    redirect_uri = socket.assigns.redirect_uri
    state = socket.assigns.state

    {:ok, code} = Developers.create_authorization_code(user, app, scopes, redirect_uri)

    redirect_url =
      redirect_uri
      |> URI.parse()
      |> Map.put(:query, URI.encode_query(%{"code" => code, "state" => state || ""}))
      |> URI.to_string()

    {:noreply, redirect(socket, external: redirect_url)}
  end

  def handle_event("deny", _params, socket) do
    redirect_uri = socket.assigns.redirect_uri
    state = socket.assigns.state

    redirect_url =
      redirect_uri
      |> URI.parse()
      |> Map.put(
        :query,
        URI.encode_query(%{"error" => "access_denied", "state" => state || ""})
      )
      |> URI.to_string()

    {:noreply, redirect(socket, external: redirect_url)}
  end

  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-server flex items-center justify-center p-4">
      <div class="w-full max-w-md bg-flint-channel rounded-lg shadow-xl p-8">
        <%= if @error do %>
          <div class="text-center">
            <h1 class="text-2xl font-bold text-flint-text mb-4">Authorization Error</h1>
            <p class="text-flint-muted">{@error}</p>
          </div>
        <% else %>
          <div class="text-center mb-6">
            <h1 class="text-2xl font-bold text-flint-text mb-2">Authorize Application</h1>
            <p class="text-flint-muted">
              <span class="text-flint-ember font-semibold">{@app.name}</span>
              wants to access your Flint account
            </p>
          </div>

          <div class="mb-6">
            <h2 class="text-sm font-medium text-flint-muted uppercase mb-3">Requested Permissions</h2>
            <ul class="space-y-2">
              <%= for scope <- @scopes do %>
                <li class="flex items-center gap-2 text-flint-text">
                  <svg class="w-4 h-4 text-flint-ember" fill="currentColor" viewBox="0 0 20 20">
                    <path
                      fill-rule="evenodd"
                      d="M16.707 5.293a1 1 0 010 1.414l-8 8a1 1 0 01-1.414 0l-4-4a1 1 0 011.414-1.414L8 12.586l7.293-7.293a1 1 0 011.414 0z"
                      clip-rule="evenodd"
                    />
                  </svg>
                  <span>{scope_label(scope)}</span>
                </li>
              <% end %>
            </ul>
          </div>

          <div class="flex gap-3">
            <button
              phx-click="deny"
              class="flex-1 px-4 py-2 rounded bg-flint-input text-flint-text hover:bg-flint-muted/30 transition"
            >
              Deny
            </button>
            <button
              phx-click="authorize"
              class="flex-1 px-4 py-2 rounded bg-flint-ember text-white font-medium hover:bg-flint-ember/90 transition"
            >
              Authorize
            </button>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp scope_label("read"), do: "Read your servers, channels, and messages"
  defp scope_label("write"), do: "Send messages and manage resources"
  defp scope_label("admin"), do: "Full administrative access"
  defp scope_label(scope), do: scope
end
