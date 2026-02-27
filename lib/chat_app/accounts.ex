defmodule ChatApp.Accounts do
  @moduledoc """
  The Accounts context.
  """

  import Ecto.Query, warn: false
  alias ChatApp.Repo

  alias ChatApp.Accounts.{User, UserToken, UserNotifier, BlockedUser, DobEncryption}

  ## Database getters

  @doc """
  Gets a user by email.

  ## Examples

      iex> get_user_by_email("foo@example.com")
      %User{}

      iex> get_user_by_email("unknown@example.com")
      nil

  """
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  @doc """
  Gets a user by email and password.

  ## Examples

      iex> get_user_by_email_and_password("foo@example.com", "correct_password")
      %User{}

      iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  @doc """
  Gets a single user.

  Raises `Ecto.NoResultsError` if the User does not exist.

  ## Examples

      iex> get_user!(123)
      %User{}

      iex> get_user!(456)
      ** (Ecto.NoResultsError)

  """
  def get_user!(id), do: Repo.get!(User, id)

  @doc """
  Searches users by username or email, excluding the given user_id.
  """
  def search_users(query, exclude_user_id) do
    search = "%#{query}%"

    from(u in User,
      where: u.id != ^exclude_user_id,
      where: ilike(u.username, ^search) or ilike(u.email, ^search),
      order_by: u.username,
      limit: 20
    )
    |> Repo.all()
  end

  ## User registration

  @doc """
  Registers a user.

  ## Examples

      iex> register_user(%{field: value})
      {:ok, %User{}}

      iex> register_user(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  ## Profile

  def change_user_profile(user, attrs \\ %{}) do
    User.profile_changeset(user, attrs)
  end

  def update_user_profile(user, attrs) do
    user
    |> User.profile_changeset(attrs)
    |> Repo.update()
  end

  ## Subscriptions

  def update_user_stripe_customer(user, attrs) do
    user
    |> User.subscription_changeset(attrs)
    |> Repo.update()
  end

  def update_user_subscription(user, attrs) do
    user
    |> User.subscription_changeset(attrs)
    |> Repo.update()
  end

  def update_user_preferences(user, attrs) do
    user
    |> User.preferences_changeset(attrs)
    |> Repo.update()
  end

  def get_user_by_stripe_customer_id(stripe_customer_id) do
    Repo.get_by(User, stripe_customer_id: stripe_customer_id)
  end

  ## Status

  def update_user_status(user, attrs) do
    user
    |> User.status_changeset(attrs)
    |> Repo.update()
  end

  def clear_expired_statuses do
    now = DateTime.utc_now()

    from(u in User,
      where: not is_nil(u.status_expires_at) and u.status_expires_at <= ^now
    )
    |> Repo.update_all(set: [status_text: nil, status_emoji: nil, status_expires_at: nil])
  end

  ## Settings

  @doc """
  Checks whether the user is in sudo mode.

  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago. The limit can be given as second argument in minutes.
  """
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user email.

  See `ChatApp.Accounts.User.email_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_email(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user email using the given token.

  If the token matches, the user email is updated and the token is deleted.
  """
  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _result} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.

  See `ChatApp.Accounts.User.password_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_password(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.

  Returns a tuple with the updated user, as well as a list of expired tokens.

  ## Examples

      iex> update_user_password(user, %{password: ...})
      {:ok, {%User{}, [...]}}

      iex> update_user_password(user, %{password: "too short"})
      {:error, %Ecto.Changeset{}}

  """
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user, opts \\ []) do
    {token, user_token} = UserToken.build_session_token(user, opts)
    Repo.insert!(user_token)
    token
  end

  @doc "Gets the most recent login IP for a user."
  def get_user_latest_ip(user_id) do
    from(t in UserToken,
      where: t.user_id == ^user_id and t.context == "session" and not is_nil(t.login_ip),
      order_by: [desc: t.inserted_at],
      limit: 1,
      select: t.login_ip
    )
    |> Repo.one()
  end

  @doc """
  Gets the user with the given signed token.

  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Gets the user with the given magic link token.
  """
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Logs the user in by magic link.

  There are three cases to consider:

  1. The user has already confirmed their email. They are logged in
     and the magic link is expired.

  2. The user has not confirmed their email and no password is set.
     In this case, the user gets confirmed, logged in, and all tokens -
     including session ones - are expired. In theory, no other tokens
     exist but we delete all of them for best security practices.

  3. The user has not confirmed their email but a password is set.
     This cannot happen in the default implementation but may be the
     source of security pitfalls. See the "Mixing magic link and password registration" section of
     `mix help phx.gen.auth`.
  """
  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      # Prevent session fixation attacks by disallowing magic links for unconfirmed users with password
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise """
        magic link log in is not allowed for unconfirmed users with a password set!

        This cannot happen with the default implementation, which indicates that you
        might have adapted the code to a different use case. Please make sure to read the
        "Mixing magic link and password registration" section of `mix help phx.gen.auth`.
        """

      {%User{confirmed_at: nil} = user, _token} ->
        user
        |> User.confirm_changeset()
        |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  @doc ~S"""
  Delivers the update email instructions to the given user.

  ## Examples

      iex> deliver_user_update_email_instructions(user, current_email, &url(~p"/users/settings/confirm-email/#{&1}"))
      {:ok, %{to: ..., body: ...}}

  """
  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)
    UserNotifier.deliver_update_email_instructions(user, update_email_url_fun.(encoded_token))
  end

  @doc """
  Delivers the magic link login instructions to the given user.
  """
  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  ## Two-Factor Authentication

  def generate_totp_secret(user) do
    secret = NimbleTOTP.secret()

    user
    |> Ecto.Changeset.change(%{totp_secret: secret})
    |> Repo.update()
    |> case do
      {:ok, user} -> {:ok, user, secret}
      error -> error
    end
  end

  def totp_uri(user, secret) do
    NimbleTOTP.otpauth_uri("Flint:#{user.email}", secret, issuer: "Flint")
  end

  def enable_totp(user, code, secret) do
    if NimbleTOTP.valid?(secret, code) do
      backup_codes =
        for _ <- 1..10, do: :crypto.strong_rand_bytes(5) |> Base.encode32(padding: false)

      hashed_codes = Enum.map(backup_codes, &Bcrypt.hash_pwd_salt/1)

      user
      |> Ecto.Changeset.change(%{
        totp_enabled: true,
        totp_secret: secret,
        backup_codes: hashed_codes
      })
      |> Repo.update()
      |> case do
        {:ok, user} -> {:ok, user, backup_codes}
        error -> error
      end
    else
      {:error, :invalid_code}
    end
  end

  def verify_totp(user, code) do
    if user.totp_enabled && user.totp_secret do
      NimbleTOTP.valid?(user.totp_secret, code)
    else
      false
    end
  end

  def verify_backup_code(user, code) do
    Enum.find_index(user.backup_codes, fn hashed ->
      Bcrypt.verify_pass(code, hashed)
    end)
    |> case do
      nil ->
        false

      index ->
        # Consume the backup code
        new_codes = List.delete_at(user.backup_codes, index)

        user
        |> Ecto.Changeset.change(%{backup_codes: new_codes})
        |> Repo.update()

        true
    end
  end

  def disable_totp(user) do
    user
    |> Ecto.Changeset.change(%{
      totp_enabled: false,
      totp_secret: nil,
      backup_codes: []
    })
    |> Repo.update()
  end

  ## COPPA / DOB

  def encrypt_dob(user, %Date{} = date_of_birth) do
    age = DobEncryption.age_from_dob(date_of_birth)

    if age < 13 do
      {:error, :underage}
    else
      {:ok, encrypted} = DobEncryption.encrypt(date_of_birth)

      changes = %{encrypted_dob: encrypted, dob_provided: true}

      # Teen safety: set restrictive DM policy for minors
      changes =
        if age < 18 do
          Map.put(changes, :dm_policy, "nobody")
        else
          changes
        end

      user
      |> Ecto.Changeset.change(changes)
      |> Repo.update()
    end
  end

  @doc "Returns true if user is 13-17 (teen) based on encrypted DOB."
  def teen?(%User{encrypted_dob: nil}), do: false
  def teen?(%User{dob_provided: false}), do: false

  def teen?(%User{encrypted_dob: encrypted_dob}) do
    case DobEncryption.decrypt(encrypted_dob) do
      {:ok, dob} ->
        age = DobEncryption.age_from_dob(dob)
        age >= 13 and age < 18

      _ ->
        false
    end
  end

  ## Blocked Users

  def block_user(blocker_id, blocked_id) do
    %BlockedUser{}
    |> BlockedUser.changeset(%{blocker_id: blocker_id, blocked_id: blocked_id})
    |> Repo.insert()
  end

  def unblock_user(blocker_id, blocked_id) do
    case Repo.get_by(BlockedUser, blocker_id: blocker_id, blocked_id: blocked_id) do
      nil -> {:error, :not_found}
      block -> Repo.delete(block)
    end
  end

  def blocked?(blocker_id, blocked_id) do
    from(b in BlockedUser,
      where: b.blocker_id == ^blocker_id and b.blocked_id == ^blocked_id
    )
    |> Repo.exists?()
  end

  def list_blocked_users(user_id) do
    from(b in BlockedUser,
      where: b.blocker_id == ^user_id,
      preload: [:blocked]
    )
    |> Repo.all()
  end

  def blocked_user_ids(user_id) do
    from(b in BlockedUser,
      where: b.blocker_id == ^user_id,
      select: b.blocked_id
    )
    |> Repo.all()
    |> MapSet.new()
  end

  ## Token helper

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end
end
