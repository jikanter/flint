defmodule ChatAppWeb.UserProfileLive do
  use ChatAppWeb, :live_view

  alias ChatApp.Accounts

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> allow_upload(:avatar,
        accept: ~w(.jpg .jpeg .png .gif .webp),
        max_entries: 1,
        max_file_size: 2_000_000
      )

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    current_user = socket.assigns.current_scope.user

    {profile_user, is_own_profile} =
      case params do
        %{"user_id" => user_id} ->
          user = Accounts.get_user!(user_id)
          {user, user.id == current_user.id}

        _ ->
          {current_user, true}
      end

    socket =
      socket
      |> assign(:profile_user, profile_user)
      |> assign(:is_own_profile, is_own_profile)
      |> assign(:editing, false)
      |> assign(:profile_form, to_form(Accounts.change_user_profile(profile_user)))

    {:noreply, socket}
  end

  @impl true
  def handle_event("edit_profile", _, socket) do
    {:noreply, assign(socket, :editing, true)}
  end

  def handle_event("cancel_edit", _, socket) do
    profile_user = socket.assigns.profile_user

    {:noreply,
     socket
     |> assign(:editing, false)
     |> assign(:profile_form, to_form(Accounts.change_user_profile(profile_user)))}
  end

  def handle_event("validate_profile", %{"user" => user_params}, socket) do
    changeset =
      socket.assigns.profile_user
      |> Accounts.change_user_profile(user_params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :profile_form, to_form(changeset))}
  end

  def handle_event("save_profile", %{"user" => user_params}, socket) do
    profile_user = socket.assigns.profile_user

    # Consume uploaded avatar
    uploaded_avatars =
      consume_uploaded_entries(socket, :avatar, fn %{path: path}, entry ->
        uploads_dir = Path.join([:code.priv_dir(:chat_app), "static", "uploads", "avatars"])
        File.mkdir_p!(uploads_dir)

        filename = "#{profile_user.id}-#{System.unique_integer([:positive])}-#{entry.client_name}"
        dest = Path.join(uploads_dir, filename)
        File.cp!(path, dest)

        {:ok, ~p"/uploads/avatars/#{filename}"}
      end)

    user_params =
      case uploaded_avatars do
        [avatar_url | _] -> Map.put(user_params, "avatar_url", avatar_url)
        _ -> user_params
      end

    case Accounts.update_user_profile(profile_user, user_params) do
      {:ok, updated_user} ->
        {:noreply,
         socket
         |> assign(:profile_user, updated_user)
         |> assign(:editing, false)
         |> assign(:profile_form, to_form(Accounts.change_user_profile(updated_user)))
         |> put_flash(:info, "Profile updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :profile_form, to_form(changeset))}
    end
  end

  def handle_event("cancel_avatar_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :avatar, ref)}
  end

  defp avatar_upload_error(:too_large), do: "Image is too large (max 2 MB)"
  defp avatar_upload_error(:too_many_files), do: "Only one avatar allowed"
  defp avatar_upload_error(:not_accepted), do: "Must be an image file (JPG, PNG, GIF, WebP)"
  defp avatar_upload_error(err), do: "Upload error: #{inspect(err)}"

  defp user_initial(name) do
    name
    |> String.trim()
    |> String.first()
    |> case do
      nil -> "?"
      char -> String.upcase(char)
    end
  end
end
