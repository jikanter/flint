defmodule ChatAppWeb.DiscoverLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Chat
  alias ChatApp.Chat.Server

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    # Teen safety: block server discovery for users under 18
    if ChatApp.Accounts.teen?(user) do
      {:ok,
       socket
       |> put_flash(:error, "Server discovery is not available for users under 18.")
       |> redirect(to: ~p"/chat")}
    else
      servers = Chat.list_discoverable_servers()

      socket =
        socket
        |> assign(:servers, servers)
        |> assign(:category, nil)
        |> assign(:search, "")
        |> assign(:categories, Server.categories())

      {:ok, socket}
    end
  end

  @impl true
  def handle_event("filter", %{"category" => category}, socket) do
    category = if category == "", do: nil, else: category
    servers = Chat.list_discoverable_servers(category: category, search: socket.assigns.search)
    {:noreply, assign(socket, servers: servers, category: category)}
  end

  @impl true
  def handle_event("search", %{"search" => search}, socket) do
    servers = Chat.list_discoverable_servers(category: socket.assigns.category, search: search)
    {:noreply, assign(socket, servers: servers, search: search)}
  end

  @impl true
  def handle_event("join", %{"server-id" => server_id}, socket) do
    user = socket.assigns.current_scope.user
    server = Chat.get_server!(server_id)

    case Chat.create_membership(server, user) do
      {:ok, _membership} ->
        {:noreply, push_navigate(socket, to: ~p"/chat/servers/#{server.id}")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not join server.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[var(--flint-bg-primary)] text-[var(--flint-text-primary)] px-4 py-8">
      <div class="max-w-5xl mx-auto">
        <div class="flex items-center justify-between mb-8">
          <h1 class="text-3xl font-bold" style="font-family: 'Instrument Serif', serif;">
            Discover Servers
          </h1>
          <.link
            navigate={~p"/chat"}
            class="text-sm text-[var(--flint-text-muted)] hover:text-[var(--flint-ember)]"
          >
            Back to chat
          </.link>
        </div>

        <%!-- Search & Filter --%>
        <div class="flex gap-4 mb-8">
          <form phx-change="search" class="flex-1">
            <input
              type="text"
              name="search"
              value={@search}
              placeholder="Search servers..."
              phx-debounce="300"
              class="w-full px-4 py-2 rounded-lg bg-[var(--flint-bg-secondary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)]"
            />
          </form>
          <form phx-change="filter">
            <select
              name="category"
              class="px-4 py-2 rounded-lg bg-[var(--flint-bg-secondary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)]"
            >
              <option value="">All Categories</option>
              <%= for cat <- @categories do %>
                <option value={cat} selected={@category == cat}>{String.capitalize(cat)}</option>
              <% end %>
            </select>
          </form>
        </div>

        <%!-- Server Grid --%>
        <%= if @servers == [] do %>
          <div class="text-center py-16 text-[var(--flint-text-muted)]">
            <p class="text-lg">No discoverable servers found</p>
            <p class="text-sm mt-2">Try a different search or category</p>
          </div>
        <% else %>
          <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
            <%= for server <- @servers do %>
              <div class="rounded-xl bg-[var(--flint-bg-secondary)] border border-[var(--flint-border)] overflow-hidden hover:border-[var(--flint-ember)] transition-colors">
                <%= if server.banner_url do %>
                  <div
                    class="h-24 bg-cover bg-center"
                    style={"background-image: url(#{server.banner_url})"}
                  />
                <% else %>
                  <div class="h-24 bg-gradient-to-br from-[var(--flint-ember)] to-[var(--flint-bg-tertiary)]" />
                <% end %>
                <div class="p-4">
                  <div class="flex items-center gap-3 mb-2">
                    <%= if server.icon_url do %>
                      <img src={server.icon_url} class="w-10 h-10 rounded-full" />
                    <% else %>
                      <div class="w-10 h-10 rounded-full bg-[var(--flint-ember)] flex items-center justify-center text-white font-bold">
                        {String.first(server.name)}
                      </div>
                    <% end %>
                    <div>
                      <h3 class="font-semibold text-sm">{server.name}</h3>
                      <p class="text-xs text-[var(--flint-text-muted)]">
                        {server.member_count} members
                      </p>
                    </div>
                  </div>
                  <%= if server.description do %>
                    <p class="text-xs text-[var(--flint-text-secondary)] mb-3 line-clamp-2">
                      {server.description}
                    </p>
                  <% end %>
                  <%= if server.category do %>
                    <span class="inline-block text-xs bg-[var(--flint-bg-tertiary)] text-[var(--flint-text-muted)] px-2 py-0.5 rounded-full mb-3">
                      {String.capitalize(server.category)}
                    </span>
                  <% end %>
                  <button
                    phx-click="join"
                    phx-value-server-id={server.id}
                    class="w-full py-2 rounded-lg bg-[var(--flint-ember)] text-white text-sm font-medium hover:opacity-90"
                  >
                    Join
                  </button>
                </div>
              </div>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end
end
