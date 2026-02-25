defmodule ChatApp.Billing do
  @moduledoc """
  The Billing context handles Stripe Connect integration for creator payments.

  This module manages:
  - Creator Stripe account onboarding
  - Payment processing
  - Payout management
  """

  import Ecto.Query, warn: false
  alias ChatApp.Repo
  alias ChatApp.Billing.StripeAccount
  alias ChatApp.Accounts.User

  @doc """
  Gets a Stripe account by user ID.
  """
  def get_stripe_account_by_user(user_id) do
    Repo.get_by(StripeAccount, user_id: user_id)
  end

  @doc """
  Gets a Stripe account by Stripe account ID.
  """
  def get_stripe_account_by_stripe_id(stripe_account_id) do
    Repo.get_by(StripeAccount, stripe_account_id: stripe_account_id)
  end

  @doc """
  Creates a Stripe Connect Express account for a user and returns the onboarding URL.

  ## Options
  - `:return_url` - URL to redirect after completing onboarding
  - `:refresh_url` - URL to redirect if onboarding link expires
  """
  def create_connect_account(%User{} = user, opts \\ []) do
    return_url = Keyword.get(opts, :return_url, "#{base_url()}/settings/payments")
    refresh_url = Keyword.get(opts, :refresh_url, "#{base_url()}/settings/payments/refresh")

    with {:ok, account} <- create_stripe_account(user),
         {:ok, _db_account} <- save_stripe_account(user, account),
         {:ok, link} <- create_account_link(account.id, return_url, refresh_url) do
      {:ok, %{account: account, onboarding_url: link.url}}
    end
  end

  @doc """
  Creates an account link for onboarding or updating account info.
  """
  def create_account_link(stripe_account_id, return_url, refresh_url) do
    Stripe.AccountLink.create(%{
      account: stripe_account_id,
      refresh_url: refresh_url,
      return_url: return_url,
      type: "account_onboarding"
    })
  end

  @doc """
  Creates a login link for an existing connected account to access their Stripe dashboard.
  """
  def create_login_link(stripe_account_id) do
    Stripe.LoginLink.create(%{account: stripe_account_id})
  end

  @doc """
  Refreshes the account status from Stripe.
  """
  def refresh_account_status(%StripeAccount{} = stripe_account) do
    case Stripe.Account.retrieve(stripe_account.stripe_account_id) do
      {:ok, account} ->
        update_stripe_account(stripe_account, %{
          charges_enabled: account.charges_enabled,
          payouts_enabled: account.payouts_enabled,
          onboarding_complete: account.details_submitted
        })

      {:error, _} = error ->
        error
    end
  end

  @doc """
  Checks if a user has a fully onboarded Stripe account.
  """
  def has_active_stripe_account?(user_id) do
    case get_stripe_account_by_user(user_id) do
      %StripeAccount{charges_enabled: true, onboarding_complete: true} -> true
      _ -> false
    end
  end

  @doc """
  Creates a payment intent for a transaction on the platform.

  The payment is split between the platform and the creator.

  ## Options
  - `:application_fee_percent` - Platform fee percentage (default: 10)
  """
  def create_payment_intent(amount_cents, currency, creator_stripe_account_id, opts \\ []) do
    application_fee_percent = Keyword.get(opts, :application_fee_percent, 10)
    application_fee = trunc(amount_cents * application_fee_percent / 100)

    Stripe.PaymentIntent.create(%{
      amount: amount_cents,
      currency: currency,
      application_fee_amount: application_fee,
      transfer_data: %{
        destination: creator_stripe_account_id
      }
    })
  end

  @doc """
  Handles Stripe webhook events.
  """
  def handle_webhook_event(%Stripe.Event{type: type, data: data}) do
    case type do
      "account.updated" ->
        handle_account_updated(data.object)

      "account.application.deauthorized" ->
        handle_account_deauthorized(data.object)

      _ ->
        {:ok, :ignored}
    end
  end

  # Private functions

  defp create_stripe_account(%User{} = user) do
    Stripe.Account.create(%{
      type: "express",
      email: user.email,
      capabilities: %{
        card_payments: %{requested: true},
        transfers: %{requested: true}
      },
      metadata: %{
        user_id: user.id,
        username: user.username
      }
    })
  end

  defp save_stripe_account(%User{} = user, %Stripe.Account{} = account) do
    %StripeAccount{}
    |> StripeAccount.changeset(%{
      user_id: user.id,
      stripe_account_id: account.id,
      charges_enabled: account.charges_enabled || false,
      payouts_enabled: account.payouts_enabled || false,
      onboarding_complete: account.details_submitted || false
    })
    |> Repo.insert()
  end

  defp update_stripe_account(%StripeAccount{} = stripe_account, attrs) do
    stripe_account
    |> StripeAccount.changeset(attrs)
    |> Repo.update()
  end

  defp handle_account_updated(%{id: stripe_account_id} = account) do
    case get_stripe_account_by_stripe_id(stripe_account_id) do
      nil ->
        {:ok, :not_found}

      stripe_account ->
        update_stripe_account(stripe_account, %{
          charges_enabled: account.charges_enabled,
          payouts_enabled: account.payouts_enabled,
          onboarding_complete: account.details_submitted
        })
    end
  end

  defp handle_account_deauthorized(%{id: stripe_account_id}) do
    case get_stripe_account_by_stripe_id(stripe_account_id) do
      nil ->
        {:ok, :not_found}

      stripe_account ->
        Repo.delete(stripe_account)
    end
  end

  defp base_url do
    Application.get_env(:chat_app, ChatAppWeb.Endpoint)[:url][:host]
    |> then(fn host -> "https://#{host}" end)
  end
end
