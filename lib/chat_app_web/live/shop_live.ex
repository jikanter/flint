defmodule ChatAppWeb.ShopLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Shop

  @impl true
  def mount(_params, _session, socket) do
    items = Shop.list_shop_items()
    decorations = Shop.list_avatar_decorations()

    user_purchases =
      if socket.assigns.current_scope.user do
        Shop.list_user_purchases(socket.assigns.current_scope.user.id)
        |> Enum.map(& &1.shop_item_id)
      else
        []
      end

    user_decorations =
      if socket.assigns.current_scope.user do
        Shop.user_decorations(socket.assigns.current_scope.user.id)
        |> Enum.map(& &1.avatar_decoration_id)
      else
        []
      end

    {:ok,
     assign(socket,
       page_title: "Shop",
       items: items,
       decorations: decorations,
       owned_item_ids: user_purchases,
       owned_decoration_ids: user_decorations,
       tab: "items"
     )}
  end

  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    {:noreply, assign(socket, :tab, tab)}
  end

  def handle_event("set_decoration", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    decoration_id = String.to_integer(id)

    case Shop.set_active_decoration(user, decoration_id) do
      {:ok, _user} ->
        {:noreply, put_flash(socket, :info, "Decoration applied!")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not apply decoration")}
    end
  end

  def handle_event("clear_decoration", _params, socket) do
    user = socket.assigns.current_scope.user

    case Shop.set_active_decoration(user, nil) do
      {:ok, _user} ->
        {:noreply, put_flash(socket, :info, "Decoration removed")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not remove decoration")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-primary text-flint-text">
      <div class="max-w-4xl mx-auto p-6">
        <h1 class="text-2xl font-bold mb-6 font-heading">Flint Shop</h1>

        <div class="flex gap-4 mb-6">
          <button
            phx-click="switch_tab"
            phx-value-tab="items"
            class={"px-4 py-2 rounded-lg font-medium #{if @tab == "items", do: "bg-flint-ember text-white", else: "bg-flint-server text-flint-muted hover:text-flint-text"}"}
          >
            Shop Items
          </button>
          <button
            phx-click="switch_tab"
            phx-value-tab="decorations"
            class={"px-4 py-2 rounded-lg font-medium #{if @tab == "decorations", do: "bg-flint-ember text-white", else: "bg-flint-server text-flint-muted hover:text-flint-text"}"}
          >
            Avatar Decorations
          </button>
        </div>

        <%= if @tab == "items" do %>
          <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            <%= for item <- @items do %>
              <div class="bg-flint-server rounded-lg p-4 border border-flint-channel">
                <%= if item.image_url do %>
                  <img src={item.image_url} class="w-full h-32 object-cover rounded mb-3" />
                <% end %>
                <h3 class="font-bold text-flint-text"><%= item.name %></h3>
                <p class="text-flint-muted text-sm mt-1"><%= item.description %></p>
                <div class="flex items-center justify-between mt-3">
                  <span class="text-flint-ember font-bold">
                    $<%= :erlang.float_to_binary(item.price_cents / 100, decimals: 2) %>
                  </span>
                  <%= if item.id in @owned_item_ids do %>
                    <span class="text-green-400 text-sm font-medium">Owned</span>
                  <% else %>
                    <button class="px-3 py-1 bg-flint-ember text-white text-sm rounded hover:bg-flint-ember/80">
                      Buy
                    </button>
                  <% end %>
                </div>
              </div>
            <% end %>
          </div>
          <%= if @items == [] do %>
            <p class="text-flint-muted text-center py-12">No items available yet.</p>
          <% end %>
        <% else %>
          <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-4">
            <%= for decoration <- @decorations do %>
              <div class="bg-flint-server rounded-lg p-4 border border-flint-channel text-center">
                <div class="w-20 h-20 mx-auto mb-3 relative">
                  <img src={decoration.image_url} class="w-full h-full object-contain" />
                </div>
                <h3 class="font-bold text-flint-text text-sm"><%= decoration.name %></h3>
                <p class="text-flint-muted text-xs"><%= decoration.category %></p>
                <div class="mt-3">
                  <%= if decoration.id in @owned_decoration_ids do %>
                    <button
                      phx-click="set_decoration"
                      phx-value-id={decoration.id}
                      class="px-3 py-1 bg-green-600 text-white text-xs rounded hover:bg-green-500"
                    >
                      Apply
                    </button>
                  <% else %>
                    <span class="text-flint-ember text-sm font-bold">
                      $<%= :erlang.float_to_binary(decoration.price_cents / 100, decimals: 2) %>
                    </span>
                  <% end %>
                </div>
              </div>
            <% end %>
          </div>
          <%= if @decorations == [] do %>
            <p class="text-flint-muted text-center py-12">No decorations available yet.</p>
          <% end %>
        <% end %>
      </div>
    </div>
    """
  end
end
