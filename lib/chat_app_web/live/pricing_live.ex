defmodule ChatAppWeb.PricingLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Billing
  alias ChatApp.Billing.Plans
  alias ChatApp.FeatureGate

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    socket =
      socket
      |> assign(:plans, Plans.all())
      |> assign(:current_plan, user.subscription_plan || "free")
      |> assign(:is_pro, FeatureGate.pro?(user))

    {:ok, socket}
  end

  @impl true
  def handle_event("checkout", %{"plan" => plan_key}, socket) do
    user = socket.assigns.current_scope.user
    prices = Application.get_env(:chat_app, :stripe_prices, %{})

    price_id =
      case plan_key do
        "pro_monthly" -> prices[:pro_monthly]
        "pro_annual" -> prices[:pro_annual]
        _ -> nil
      end

    if price_id do
      case Billing.create_checkout_session(user, price_id) do
        {:ok, session} ->
          {:noreply, redirect(socket, external: session.url)}

        {:error, _reason} ->
          {:noreply, put_flash(socket, :error, "Unable to start checkout. Please try again.")}
      end
    else
      {:noreply, put_flash(socket, :error, "Invalid plan selected.")}
    end
  end

  @impl true
  def handle_event("manage", _params, socket) do
    user = socket.assigns.current_scope.user

    case Billing.create_portal_session(user) do
      {:ok, session} ->
        {:noreply, redirect(socket, external: session.url)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Unable to open billing portal.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[var(--flint-bg-primary)] text-[var(--flint-text-primary)] flex flex-col items-center py-16 px-4">
      <h1 class="text-4xl font-bold mb-2" style="font-family: 'Instrument Serif', serif;">
        Flint Pro
      </h1>
      <p class="text-[var(--flint-text-secondary)] mb-12 text-center max-w-lg">
        Unlock larger uploads, more servers, higher quality voice, and server insights.
      </p>

      <div class="grid grid-cols-1 md:grid-cols-3 gap-6 max-w-4xl w-full">
        <%!-- Free Plan --%>
        <div class="rounded-xl border border-[var(--flint-border)] bg-[var(--flint-bg-secondary)] p-6">
          <h2 class="text-xl font-semibold mb-1">Free</h2>
          <p class="text-3xl font-bold mb-4">
            $0<span class="text-sm text-[var(--flint-text-muted)]">/mo</span>
          </p>
          <ul class="space-y-2 text-sm text-[var(--flint-text-secondary)]">
            <li>8 MB file uploads</li>
            <li>10 custom emoji per server</li>
            <li>3 servers owned</li>
            <li>96 kbps voice</li>
          </ul>
          <%= if @current_plan == "free" do %>
            <div class="mt-6 text-center text-sm text-[var(--flint-text-muted)]">Current plan</div>
          <% end %>
        </div>

        <%!-- Pro Monthly --%>
        <div class="rounded-xl border-2 border-[var(--flint-ember)] bg-[var(--flint-bg-secondary)] p-6 relative">
          <div class="absolute -top-3 left-1/2 -translate-x-1/2 bg-[var(--flint-ember)] text-white text-xs px-3 py-1 rounded-full font-medium">
            Popular
          </div>
          <h2 class="text-xl font-semibold mb-1">Pro Monthly</h2>
          <p class="text-3xl font-bold mb-4">
            $9.99<span class="text-sm text-[var(--flint-text-muted)]">/mo</span>
          </p>
          <ul class="space-y-2 text-sm text-[var(--flint-text-secondary)]">
            <li>50 MB file uploads</li>
            <li>50 custom emoji per server</li>
            <li>10 servers owned</li>
            <li>384 kbps voice</li>
            <li>Server insights</li>
          </ul>
          <%= if @is_pro do %>
            <button
              phx-click="manage"
              class="mt-6 w-full py-2 rounded-lg bg-[var(--flint-bg-tertiary)] text-sm hover:opacity-80"
            >
              Manage Subscription
            </button>
          <% else %>
            <button
              phx-click="checkout"
              phx-value-plan="pro_monthly"
              class="mt-6 w-full py-2 rounded-lg bg-[var(--flint-ember)] text-white text-sm font-medium hover:opacity-90"
            >
              Upgrade
            </button>
          <% end %>
        </div>

        <%!-- Pro Annual --%>
        <div class="rounded-xl border border-[var(--flint-border)] bg-[var(--flint-bg-secondary)] p-6">
          <h2 class="text-xl font-semibold mb-1">Pro Annual</h2>
          <p class="text-3xl font-bold mb-4">
            $7.99<span class="text-sm text-[var(--flint-text-muted)]">/mo</span>
          </p>
          <p class="text-xs text-[var(--flint-text-muted)] -mt-3 mb-4">$95.88 billed annually</p>
          <ul class="space-y-2 text-sm text-[var(--flint-text-secondary)]">
            <li>Everything in Pro Monthly</li>
            <li>Save 20%</li>
          </ul>
          <%= if @is_pro do %>
            <button
              phx-click="manage"
              class="mt-6 w-full py-2 rounded-lg bg-[var(--flint-bg-tertiary)] text-sm hover:opacity-80"
            >
              Manage Subscription
            </button>
          <% else %>
            <button
              phx-click="checkout"
              phx-value-plan="pro_annual"
              class="mt-6 w-full py-2 rounded-lg bg-[var(--flint-bg-tertiary)] text-sm font-medium hover:opacity-80"
            >
              Upgrade
            </button>
          <% end %>
        </div>
      </div>

      <.link
        navigate={~p"/chat"}
        class="mt-8 text-sm text-[var(--flint-text-muted)] hover:text-[var(--flint-ember)]"
      >
        Back to chat
      </.link>
    </div>
    """
  end
end
