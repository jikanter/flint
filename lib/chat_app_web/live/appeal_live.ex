defmodule ChatAppWeb.AppealLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Chat.Ban
  alias ChatApp.Moderation

  @impl true
  def mount(%{"ban_id" => ban_id}, _session, socket) do
    user = socket.assigns.current_scope.user

    case ChatApp.Repo.get(Ban, ban_id) do
      nil ->
        {:ok, socket |> put_flash(:error, "Ban not found.") |> redirect(to: ~p"/chat")}

      ban ->
        if ban.user_id != user.id do
          {:ok, socket |> put_flash(:error, "Not authorized.") |> redirect(to: ~p"/chat")}
        else
          ban = ChatApp.Repo.preload(ban, [:server])

          {:ok,
           socket
           |> assign(:ban, ban)
           |> assign(:submitted, false)
           |> assign(:reason, "")}
        end
    end
  end

  @impl true
  def handle_event("submit_appeal", %{"reason" => reason}, socket) do
    user = socket.assigns.current_scope.user
    ban = socket.assigns.ban

    case Moderation.create_appeal(%{
           ban_id: ban.id,
           user_id: user.id,
           reason: reason
         }) do
      {:ok, _appeal} ->
        {:noreply, assign(socket, :submitted, true)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to submit appeal.")}
    end
  end

  @impl true
  def handle_event("update_reason", %{"reason" => reason}, socket) do
    {:noreply, assign(socket, :reason, reason)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-server flex items-center justify-center p-4">
      <div class="bg-flint-channel rounded-lg p-8 max-w-lg w-full shadow-xl">
        <h1 class="font-display text-2xl font-bold text-flint-text mb-2">Appeal Your Ban</h1>
        <p class="text-flint-muted text-sm mb-6">
          You were banned from <span class="text-flint-ember font-semibold">{@ban.server.name}</span>.
          <%= if @ban.reason do %>
            <br />Reason: <em>{@ban.reason}</em>
          <% end %>
        </p>

        <%= if @submitted do %>
          <div class="bg-green-500/10 border border-green-500/30 rounded p-4">
            <p class="text-green-400 font-semibold">Appeal submitted!</p>
            <p class="text-flint-muted text-sm mt-1">
              A moderator will review your appeal. You'll be notified of the outcome.
            </p>
          </div>
        <% else %>
          <form phx-submit="submit_appeal" class="space-y-4">
            <div>
              <label class="block text-sm font-medium text-flint-muted mb-1">
                Why should your ban be reconsidered?
              </label>
              <textarea
                name="reason"
                rows="5"
                value={@reason}
                phx-change="update_reason"
                required
                minlength="10"
                maxlength="2000"
                placeholder="Explain your situation..."
                class="w-full bg-flint-input text-flint-text rounded px-3 py-2 border-0 placeholder-flint-muted text-sm resize-none"
              />
            </div>
            <button
              type="submit"
              class="w-full px-4 py-2 bg-flint-ember text-white rounded font-medium hover:bg-flint-ember/80"
            >
              Submit Appeal
            </button>
          </form>
        <% end %>

        <div class="mt-6 text-center">
          <.link href={~p"/chat"} class="text-flint-muted text-sm hover:text-flint-text">
            Back to Chat
          </.link>
        </div>
      </div>
    </div>
    """
  end
end
