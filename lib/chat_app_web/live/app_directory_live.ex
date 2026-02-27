defmodule ChatAppWeb.AppDirectoryLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Developers

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:apps, Developers.list_app_listings())
     |> assign(:search, "")
     |> assign(:category, nil)}
  end

  @impl true
  def handle_event("search", %{"query" => query}, socket) do
    apps = Developers.list_app_listings(search: query, category: socket.assigns.category)
    {:noreply, assign(socket, apps: apps, search: query)}
  end

  def handle_event("filter_category", %{"category" => category}, socket) do
    category = if category == "", do: nil, else: category
    apps = Developers.list_app_listings(search: socket.assigns.search, category: category)
    {:noreply, assign(socket, apps: apps, category: category)}
  end

  def handle_event("install", %{"app-id" => app_id, "server-id" => server_id}, socket) do
    user = socket.assigns.current_scope.user

    case Developers.install_app(String.to_integer(app_id), String.to_integer(server_id), user.id) do
      {:ok, _} ->
        {:noreply, put_flash(socket, :info, "App installed")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to install app")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-server">
      <div class="max-w-4xl mx-auto px-4 py-8">
        <h1 class="text-3xl font-bold text-flint-text font-display mb-2">App Directory</h1>
        <p class="text-flint-muted mb-8">
          Discover and install apps for your Flint servers.
        </p>

        <div class="flex gap-4 mb-8">
          <form phx-submit="search" class="flex-1">
            <input
              type="text"
              name="query"
              value={@search}
              placeholder="Search apps..."
              phx-debounce="300"
              class="w-full bg-flint-input text-flint-text rounded-lg px-4 py-2 border border-flint-muted/20 focus:border-flint-ember focus:outline-none"
            />
          </form>
          <select
            phx-change="filter_category"
            name="category"
            class="bg-flint-input text-flint-text rounded-lg px-4 py-2 border border-flint-muted/20"
          >
            <option value="">All Categories</option>
            <option :for={cat <- ~w(moderation fun utility music social productivity)} value={cat}>
              {String.capitalize(cat)}
            </option>
          </select>
        </div>

        <%= if @apps == [] do %>
          <div class="text-center py-16">
            <p class="text-flint-muted text-lg">No apps found.</p>
            <p class="text-flint-muted text-sm mt-2">
              Build your own at
              <a href="/developers" class="text-flint-ember hover:underline">/developers</a>
            </p>
          </div>
        <% else %>
          <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div
              :for={app <- @apps}
              class="bg-flint-channel rounded-lg p-5 border border-flint-input hover:border-flint-ember/30 transition"
            >
              <div class="flex items-start gap-4">
                <div class="w-12 h-12 rounded-lg bg-flint-ember/20 flex items-center justify-center text-flint-ember font-bold text-lg shrink-0">
                  {String.first(app.name)}
                </div>
                <div class="flex-1 min-w-0">
                  <div class="flex items-center gap-2">
                    <h3 class="text-flint-text font-semibold truncate">{app.name}</h3>
                    <%= if app.verified do %>
                      <span class="text-flint-ember text-xs">Verified</span>
                    <% end %>
                  </div>
                  <p class="text-sm text-flint-muted mt-1">
                    {app.short_description || app.description || "No description"}
                  </p>
                  <div class="flex items-center gap-3 mt-3 text-xs text-flint-muted">
                    <%= if app.category do %>
                      <span class="bg-flint-input px-2 py-0.5 rounded">
                        {String.capitalize(app.category)}
                      </span>
                    <% end %>
                    <span>{app.install_count} installs</span>
                  </div>
                </div>
              </div>
            </div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end
end
