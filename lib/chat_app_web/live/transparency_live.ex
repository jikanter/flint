defmodule ChatAppWeb.TransparencyLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Moderation

  @impl true
  def mount(_params, _session, socket) do
    stats = Moderation.transparency_stats(4)
    {:ok, assign(socket, :stats, stats)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-server">
      <div class="max-w-3xl mx-auto px-4 py-12">
        <h1 class="font-display text-3xl font-bold text-flint-text mb-2">Transparency Report</h1>
        <p class="text-flint-muted mb-8">
          Flint is committed to transparency about our safety and moderation practices.
          Below are quarterly statistics on enforcement actions.
        </p>

        <div class="overflow-x-auto">
          <table class="w-full text-sm">
            <thead>
              <tr class="border-b border-flint-input">
                <th class="text-left py-3 px-4 text-flint-muted font-semibold">Period</th>
                <th class="text-right py-3 px-4 text-flint-muted font-semibold">Reports</th>
                <th class="text-right py-3 px-4 text-flint-muted font-semibold">Bans</th>
                <th class="text-right py-3 px-4 text-flint-muted font-semibold">Appeals</th>
                <th class="text-right py-3 px-4 text-flint-muted font-semibold">DMCA Claims</th>
              </tr>
            </thead>
            <tbody>
              <%= for stat <- @stats do %>
                <tr class="border-b border-flint-input/50">
                  <td class="py-3 px-4 text-flint-text font-medium">{stat.period}</td>
                  <td class="py-3 px-4 text-right text-flint-text">{stat.reports}</td>
                  <td class="py-3 px-4 text-right text-flint-text">{stat.bans}</td>
                  <td class="py-3 px-4 text-right text-flint-text">{stat.appeals}</td>
                  <td class="py-3 px-4 text-right text-flint-text">{stat.dmca}</td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>

        <div class="mt-8 text-flint-muted text-xs">
          <p>This report is updated automatically. Data covers the last 4 quarters.</p>
          <p class="mt-1">
            For DMCA takedown requests, visit <.link
              href={~p"/dmca"}
              class="text-flint-ember hover:underline"
            >/dmca</.link>.
          </p>
        </div>
      </div>
    </div>
    """
  end
end
