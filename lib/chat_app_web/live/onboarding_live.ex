defmodule ChatAppWeb.OnboardingLive do
  use ChatAppWeb, :live_view

  alias ChatApp.{Accounts, Chat}

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    # Already onboarded? Redirect to chat
    if user.onboarding_completed do
      {:ok, push_navigate(socket, to: ~p"/chat")}
    else
      socket =
        socket
        |> assign(:step, 1)
        |> assign(:username, user.username || "")
        |> assign(:server_name, "")
        |> assign(:invite_code, "")
        |> assign(:action, nil)
        |> allow_upload(:avatar,
          accept: ~w(.jpg .jpeg .png .gif .webp),
          max_entries: 1,
          max_file_size: 2_000_000
        )

      {:ok, socket}
    end
  end

  @impl true
  def handle_event("next", _params, %{assigns: %{step: 1}} = socket) do
    {:noreply, assign(socket, :step, 2)}
  end

  def handle_event("update_username", %{"username" => username}, socket) do
    {:noreply, assign(socket, :username, username)}
  end

  def handle_event("save_profile", %{"username" => username}, socket) do
    user = socket.assigns.current_scope.user

    uploaded_avatars =
      consume_uploaded_entries(socket, :avatar, fn %{path: path}, entry ->
        key = "avatars/#{user.id}-#{System.unique_integer([:positive])}-#{entry.client_name}"
        {:ok, url} = ChatApp.Uploads.store(path, key, entry.client_type)
        {:ok, url}
      end)

    attrs =
      case uploaded_avatars do
        [avatar_url | _] -> %{"username" => username, "avatar_url" => avatar_url}
        _ -> %{"username" => username}
      end

    case Accounts.update_user_profile(user, attrs) do
      {:ok, _user} ->
        {:noreply, assign(socket, step: 3)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Could not update profile. Username may be taken.")}
    end
  end

  def handle_event("validate_avatar", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("choose_create", _params, socket) do
    {:noreply, assign(socket, :action, :create)}
  end

  def handle_event("choose_join", _params, socket) do
    {:noreply, assign(socket, :action, :join)}
  end

  def handle_event("create_server", %{"name" => name}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.create_server(%{name: name}, user) do
      {:ok, _server} -> finish_onboarding(socket)
      {:error, _} -> {:noreply, put_flash(socket, :error, "Could not create server.")}
    end
  end

  def handle_event("join_server", %{"code" => code}, socket) do
    user = socket.assigns.current_scope.user

    case Chat.get_server_by_invite_code(code) do
      nil ->
        {:noreply, put_flash(socket, :error, "Invalid invite code.")}

      server ->
        case Chat.create_membership(server, user) do
          {:ok, _} -> finish_onboarding(socket)
          {:error, _} -> {:noreply, put_flash(socket, :error, "Could not join server.")}
        end
    end
  end

  def handle_event("skip", _params, socket) do
    finish_onboarding(socket)
  end

  defp finish_onboarding(socket) do
    user = socket.assigns.current_scope.user

    {:ok, _user} =
      user
      |> Ecto.Changeset.change(%{onboarding_completed: true})
      |> ChatApp.Repo.update()

    {:noreply, push_navigate(socket, to: ~p"/chat")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[var(--flint-bg-primary)] flex items-center justify-center px-4">
      <div class="max-w-md w-full">
        <%!-- Step 1: Welcome --%>
        <%= if @step == 1 do %>
          <div class="text-center">
            <h1
              class="text-4xl font-bold text-[var(--flint-text-primary)] mb-2"
              style="font-family: 'Instrument Serif', serif;"
            >
              Welcome to Flint
            </h1>
            <p class="text-[var(--flint-text-secondary)] mb-8">
              Let's get you set up in just a few steps.
            </p>
            <button
              phx-click="next"
              class="px-8 py-3 bg-[var(--flint-ember)] text-white rounded-lg font-medium hover:opacity-90"
            >
              Get Started
            </button>
          </div>
        <% end %>

        <%!-- Step 2: Profile Setup --%>
        <%= if @step == 2 do %>
          <div>
            <h2 class="text-2xl font-bold text-[var(--flint-text-primary)] mb-6 text-center">
              Set up your profile
            </h2>
            <form phx-submit="save_profile" phx-change="update_username" class="space-y-6">
              <div class="flex justify-center">
                <.live_file_input upload={@uploads.avatar} class="hidden" />
                <label
                  for={@uploads.avatar.ref}
                  class="cursor-pointer w-20 h-20 rounded-full bg-[var(--flint-bg-tertiary)] flex items-center justify-center text-[var(--flint-text-muted)] hover:opacity-80"
                >
                  <span class="text-3xl">+</span>
                </label>
              </div>
              <div>
                <label class="block text-sm text-[var(--flint-text-secondary)] mb-1">Username</label>
                <input
                  type="text"
                  name="username"
                  value={@username}
                  class="w-full px-4 py-2 rounded-lg bg-[var(--flint-bg-tertiary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)]"
                  required
                  minlength="2"
                  maxlength="32"
                />
              </div>
              <button
                type="submit"
                class="w-full py-3 bg-[var(--flint-ember)] text-white rounded-lg font-medium hover:opacity-90"
              >
                Continue
              </button>
            </form>
          </div>
        <% end %>

        <%!-- Step 3: Create or Join Server --%>
        <%= if @step == 3 do %>
          <div>
            <h2 class="text-2xl font-bold text-[var(--flint-text-primary)] mb-6 text-center">
              Join or create a server
            </h2>

            <%= if is_nil(@action) do %>
              <div class="space-y-4">
                <button
                  phx-click="choose_create"
                  class="w-full py-4 rounded-xl bg-[var(--flint-bg-secondary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)] hover:border-[var(--flint-ember)] text-left px-6"
                >
                  <div class="font-semibold">Create a server</div>
                  <div class="text-sm text-[var(--flint-text-muted)]">Start your own community</div>
                </button>
                <button
                  phx-click="choose_join"
                  class="w-full py-4 rounded-xl bg-[var(--flint-bg-secondary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)] hover:border-[var(--flint-ember)] text-left px-6"
                >
                  <div class="font-semibold">Join a server</div>
                  <div class="text-sm text-[var(--flint-text-muted)]">Enter an invite code</div>
                </button>
                <button
                  phx-click="skip"
                  class="w-full py-2 text-sm text-[var(--flint-text-muted)] hover:text-[var(--flint-ember)]"
                >
                  Skip for now
                </button>
              </div>
            <% end %>

            <%= if @action == :create do %>
              <form phx-submit="create_server" class="space-y-4">
                <div>
                  <label class="block text-sm text-[var(--flint-text-secondary)] mb-1">
                    Server Name
                  </label>
                  <input
                    type="text"
                    name="name"
                    class="w-full px-4 py-2 rounded-lg bg-[var(--flint-bg-tertiary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)]"
                    required
                    minlength="1"
                    maxlength="100"
                    placeholder="My Awesome Server"
                  />
                </div>
                <button
                  type="submit"
                  class="w-full py-3 bg-[var(--flint-ember)] text-white rounded-lg font-medium hover:opacity-90"
                >
                  Create Server
                </button>
              </form>
            <% end %>

            <%= if @action == :join do %>
              <form phx-submit="join_server" class="space-y-4">
                <div>
                  <label class="block text-sm text-[var(--flint-text-secondary)] mb-1">
                    Invite Code
                  </label>
                  <input
                    type="text"
                    name="code"
                    class="w-full px-4 py-2 rounded-lg bg-[var(--flint-bg-tertiary)] border border-[var(--flint-border)] text-[var(--flint-text-primary)]"
                    required
                    placeholder="Enter invite code"
                  />
                </div>
                <button
                  type="submit"
                  class="w-full py-3 bg-[var(--flint-ember)] text-white rounded-lg font-medium hover:opacity-90"
                >
                  Join Server
                </button>
              </form>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end
end
