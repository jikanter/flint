defmodule ChatAppWeb.DmcaLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Moderation

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:submitted, false)
     |> assign(
       :form,
       to_form(%{
         "claimant_name" => "",
         "claimant_email" => "",
         "content_url" => "",
         "description" => ""
       })
     )}
  end

  @impl true
  def handle_event("validate", %{"form" => params}, socket) do
    {:noreply, assign(socket, :form, to_form(params))}
  end

  @impl true
  def handle_event("submit_claim", %{"form" => params}, socket) do
    case Moderation.create_dmca_claim(params) do
      {:ok, _claim} ->
        {:noreply, assign(socket, :submitted, true)}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-flint-server">
      <div class="max-w-2xl mx-auto px-4 py-12">
        <h1 class="font-display text-3xl font-bold text-flint-text mb-2">DMCA Takedown Request</h1>
        <p class="text-flint-muted mb-8">
          If you believe content on Flint infringes your copyright, please submit a takedown request below.
        </p>

        <%= if @submitted do %>
          <div class="bg-green-500/10 border border-green-500/30 rounded-lg p-6">
            <h2 class="text-green-400 font-semibold text-lg mb-2">Claim Submitted</h2>
            <p class="text-flint-muted">
              Your DMCA takedown request has been received. Our team will review it and take appropriate action.
              You will be contacted at the email address provided.
            </p>
          </div>
        <% else %>
          <.form for={@form} phx-submit="submit_claim" phx-change="validate" class="space-y-6">
            <div>
              <label class="block text-sm font-medium text-flint-muted mb-1">Your Full Name</label>
              <input
                type="text"
                name="form[claimant_name]"
                value={@form[:claimant_name].value}
                required
                class="w-full bg-flint-input text-flint-text rounded px-3 py-2 border-0 placeholder-flint-muted"
              />
            </div>
            <div>
              <label class="block text-sm font-medium text-flint-muted mb-1">Your Email</label>
              <input
                type="email"
                name="form[claimant_email]"
                value={@form[:claimant_email].value}
                required
                class="w-full bg-flint-input text-flint-text rounded px-3 py-2 border-0 placeholder-flint-muted"
              />
            </div>
            <div>
              <label class="block text-sm font-medium text-flint-muted mb-1">
                URL of Infringing Content
              </label>
              <input
                type="url"
                name="form[content_url]"
                value={@form[:content_url].value}
                required
                placeholder="https://..."
                class="w-full bg-flint-input text-flint-text rounded px-3 py-2 border-0 placeholder-flint-muted"
              />
            </div>
            <div>
              <label class="block text-sm font-medium text-flint-muted mb-1">Description</label>
              <textarea
                name="form[description]"
                rows="5"
                required
                placeholder="Describe the copyrighted work and how it is being infringed..."
                class="w-full bg-flint-input text-flint-text rounded px-3 py-2 border-0 placeholder-flint-muted resize-none"
              >{@form[:description].value}</textarea>
            </div>
            <p class="text-flint-muted text-xs">
              By submitting this form, you confirm under penalty of perjury that you are the copyright owner
              or authorized to act on their behalf, and that the information provided is accurate.
            </p>
            <button
              type="submit"
              class="w-full px-4 py-3 bg-flint-ember text-white rounded-lg font-medium hover:bg-flint-ember/80"
            >
              Submit DMCA Claim
            </button>
          </.form>
        <% end %>
      </div>
    </div>
    """
  end
end
