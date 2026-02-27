defmodule ChatApp.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  schema "users" do
    field :email, :string
    field :username, :string
    field :avatar_url, :string
    field :about_me, :string
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :confirmed_at, :utc_datetime
    field :authenticated_at, :utc_datetime, virtual: true
    field :dm_policy, :string, default: "everyone"
    field :totp_secret, :binary, redact: true
    field :totp_enabled, :boolean, default: false
    field :backup_codes, {:array, :string}, default: [], redact: true
    field :encrypted_dob, :binary, redact: true
    field :dob_provided, :boolean, default: false
    field :date_of_birth, :date, virtual: true
    field :theme, :string, default: "dark"

    # Subscription fields
    field :stripe_customer_id, :string
    field :subscription_status, :string, default: "free"
    field :subscription_plan, :string
    field :subscription_expires_at, :utc_datetime
    field :email_digest, :string, default: "weekly"

    # Status
    field :status_text, :string
    field :status_emoji, :string
    field :status_expires_at, :utc_datetime

    # Badges
    field :badges, {:array, :string}, default: []

    # Avatar decoration
    belongs_to :avatar_decoration, ChatApp.Shop.AvatarDecoration

    # Onboarding
    field :onboarding_completed, :boolean, default: false

    # Referrals
    field :referral_code, :string
    field :referred_by_id, :id

    # Bot accounts
    field :bot, :boolean, default: false
    belongs_to :bot_owner, ChatApp.Accounts.User

    # Phone verification & fingerprinting
    field :phone_hash, :string
    field :phone_verified, :boolean, default: false
    field :fingerprint_hash, :string

    # Rich presence
    field :custom_status, :string

    timestamps(type: :utc_datetime)
  end

  @doc """
  A user changeset for registration. Validates email and username.
  """
  def registration_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email, :username])
    |> validate_required([:username])
    |> validate_length(:username, min: 2, max: 32)
    |> validate_format(:username, ~r/^[a-zA-Z0-9_]+$/,
      message: "only letters, numbers, and underscores"
    )
    |> unsafe_validate_unique(:username, ChatApp.Repo)
    |> unique_constraint(:username)
    |> validate_email(opts)
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email])
    |> validate_email(opts)
  end

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:email])
      |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
        message: "must have the @ sign and no spaces"
      )
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:email, ChatApp.Repo)
      |> unique_constraint(:email)
      |> validate_email_changed()
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "did not change")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    # Examples of additional password validation:
    # |> validate_format(:password, ~r/[a-z]/, message: "at least one lower case character")
    # |> validate_format(:password, ~r/[A-Z]/, message: "at least one upper case character")
    # |> validate_format(:password, ~r/[!?@#$%^&*_0-9]/, message: "at least one digit or punctuation character")
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  A user changeset for updating profile fields (username, about_me, avatar_url).
  """
  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :about_me, :avatar_url, :dm_policy, :theme])
    |> validate_required([:username])
    |> validate_length(:username, min: 2, max: 32)
    |> validate_format(:username, ~r/^[a-zA-Z0-9_]+$/,
      message: "only letters, numbers, and underscores"
    )
    |> validate_length(:about_me, max: 500)
    |> validate_inclusion(:dm_policy, ~w(everyone server_members nobody))
    |> validate_inclusion(:theme, ~w(dark light))
    |> unsafe_validate_unique(:username, ChatApp.Repo)
    |> unique_constraint(:username)
  end

  @doc """
  Internal changeset for updating subscription data from Stripe webhooks.
  """
  def subscription_changeset(user, attrs) do
    user
    |> cast(attrs, [
      :stripe_customer_id,
      :subscription_status,
      :subscription_plan,
      :subscription_expires_at
    ])
    |> unique_constraint(:stripe_customer_id)
  end

  @doc """
  Changeset for user-editable preferences like email digest frequency.
  """
  def preferences_changeset(user, attrs) do
    user
    |> cast(attrs, [:email_digest])
    |> validate_inclusion(:email_digest, ~w(daily weekly off))
  end

  @doc """
  A changeset for creating bot accounts.
  """
  def bot_changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :avatar_url, :about_me, :bot, :bot_owner_id])
    |> validate_required([:username, :bot, :bot_owner_id])
    |> validate_length(:username, min: 2, max: 32)
    |> validate_format(:username, ~r/^[a-zA-Z0-9_]+$/,
      message: "only letters, numbers, and underscores"
    )
    |> unsafe_validate_unique(:username, ChatApp.Repo)
    |> unique_constraint(:username)
    |> unique_constraint(:email)
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = DateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  @doc """
  Changeset for updating custom status (text, emoji, expiry).
  """
  def status_changeset(user, attrs) do
    user
    |> cast(attrs, [:status_text, :status_emoji, :status_expires_at])
    |> validate_length(:status_text, max: 128)
    |> validate_length(:status_emoji, max: 32)
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%ChatApp.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end
end
