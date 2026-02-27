defmodule ChatApp.Billing do
  @moduledoc """
  The Billing context handles Stripe Connect integration for creator payments.

  This module manages:
  - Creator Stripe account onboarding
  - Payment processing
  - Payout management
  """

  import Ecto.Query, warn: false
  require Logger
  alias ChatApp.Repo
  alias ChatApp.Billing.StripeAccount
  alias ChatApp.Accounts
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

  ## Shop Payments

  @doc """
  Creates a payment intent for a shop item purchase (no connected account — platform-only).
  """
  def create_shop_payment_intent(%User{} = user, amount_cents) do
    with {:ok, customer_id} <- get_or_create_customer(user) do
      Stripe.PaymentIntent.create(%{
        amount: amount_cents,
        currency: "usd",
        customer: customer_id,
        metadata: %{user_id: user.id, type: "shop"}
      })
    end
  end

  ## Platform Subscriptions (Flint Pro)

  @doc """
  Gets or creates a Stripe Customer for a user.
  """
  def get_or_create_customer(%User{} = user) do
    case user.stripe_customer_id do
      nil ->
        case Stripe.Customer.create(%{email: user.email, metadata: %{user_id: user.id}}) do
          {:ok, customer} ->
            {:ok, _user} =
              Accounts.update_user_stripe_customer(user, %{stripe_customer_id: customer.id})

            {:ok, customer.id}

          {:error, _} = error ->
            error
        end

      customer_id ->
        {:ok, customer_id}
    end
  end

  @doc """
  Creates a Stripe Checkout Session for a platform subscription.
  """
  def create_checkout_session(%User{} = user, price_id, opts \\ []) do
    success_url = Keyword.get(opts, :success_url, "#{base_url()}/chat?subscription=success")
    cancel_url = Keyword.get(opts, :cancel_url, "#{base_url()}/pricing")

    with {:ok, customer_id} <- get_or_create_customer(user) do
      Stripe.Checkout.Session.create(%{
        customer: customer_id,
        mode: "subscription",
        line_items: [%{price: price_id, quantity: 1}],
        success_url: success_url,
        cancel_url: cancel_url,
        metadata: %{user_id: user.id, type: "platform"}
      })
    end
  end

  @doc """
  Creates a Stripe Customer Portal session for managing subscriptions.
  """
  def create_portal_session(%User{} = user) do
    case user.stripe_customer_id do
      nil ->
        {:error, :no_customer}

      customer_id ->
        Stripe.BillingPortal.Session.create(%{
          customer: customer_id,
          return_url: "#{base_url()}/chat"
        })
    end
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

      "checkout.session.completed" ->
        handle_checkout_completed(data.object)

      "customer.subscription.updated" ->
        handle_subscription_updated(data.object)

      "customer.subscription.deleted" ->
        handle_subscription_deleted(data.object)

      "invoice.payment_failed" ->
        handle_payment_failed(data.object)

      _ ->
        {:ok, :ignored}
    end
  end

  ## Creator Tiers

  alias ChatApp.Billing.{CreatorTier, ServerSubscription}

  @doc """
  Creates a creator tier for a server.
  """
  def create_creator_tier(server_id, attrs) do
    %CreatorTier{}
    |> CreatorTier.changeset(Map.put(attrs, :server_id, server_id))
    |> Repo.insert()
  end

  @doc """
  Lists all tiers for a server.
  """
  def list_tiers(server_id) do
    from(t in CreatorTier,
      where: t.server_id == ^server_id and t.active == true,
      order_by: [asc: t.position]
    )
    |> Repo.all()
  end

  @doc """
  Gets a single creator tier.
  """
  def get_tier!(id), do: Repo.get!(CreatorTier, id)

  @doc """
  Updates a creator tier.
  """
  def update_tier(%CreatorTier{} = tier, attrs) do
    tier
    |> CreatorTier.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Subscribes a user to a server's creator tier via Stripe Checkout.
  Uses connected account with 90/10 revenue split.
  """
  def subscribe_to_server(%User{} = user, %CreatorTier{} = tier, opts \\ []) do
    success_url =
      Keyword.get(
        opts,
        :success_url,
        "#{base_url()}/chat/servers/#{tier.server_id}?subscribed=true"
      )

    cancel_url = Keyword.get(opts, :cancel_url, "#{base_url()}/chat/servers/#{tier.server_id}")

    # Get the server owner's connected account
    server = Repo.preload(tier, :server).server

    case get_stripe_account_by_user(server.owner_id) do
      nil ->
        {:error, :creator_not_onboarded}

      stripe_account ->
        with {:ok, customer_id} <- get_or_create_customer(user) do
          Stripe.Checkout.Session.create(%{
            customer: customer_id,
            mode: "subscription",
            line_items: [%{price: tier.stripe_price_id, quantity: 1}],
            success_url: success_url,
            cancel_url: cancel_url,
            subscription_data: %{
              application_fee_percent: 10,
              transfer_data: %{destination: stripe_account.stripe_account_id}
            },
            metadata: %{
              type: "creator",
              user_id: user.id,
              server_id: tier.server_id,
              tier_id: tier.id
            }
          })
        end
    end
  end

  @doc """
  Cancels a server subscription.
  """
  def cancel_server_subscription(%ServerSubscription{} = sub) do
    case sub.stripe_subscription_id do
      nil ->
        sub
        |> ServerSubscription.changeset(%{status: "canceled"})
        |> Repo.update()

      stripe_sub_id ->
        case Stripe.Subscription.update(stripe_sub_id, %{cancel_at_period_end: true}) do
          {:ok, _} ->
            sub
            |> ServerSubscription.changeset(%{status: "canceling"})
            |> Repo.update()

          {:error, _} = error ->
            error
        end
    end
  end

  @doc """
  Gets a server subscription for a user and server.
  """
  def get_server_subscription(user_id, server_id) do
    Repo.get_by(ServerSubscription, user_id: user_id, server_id: server_id)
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

  defp handle_checkout_completed(%{customer: customer_id, metadata: metadata} = session) do
    case metadata do
      %{"type" => "platform"} ->
        case Accounts.get_user_by_stripe_customer_id(customer_id) do
          nil ->
            Logger.warning("Checkout completed for unknown customer: #{customer_id}")
            {:ok, :not_found}

          user ->
            # Fetch the subscription to get plan details
            case session do
              %{subscription: sub_id} when is_binary(sub_id) ->
                case Stripe.Subscription.retrieve(sub_id) do
                  {:ok, subscription} ->
                    plan = plan_from_price_id(subscription)

                    Accounts.update_user_subscription(user, %{
                      subscription_status: "active",
                      subscription_plan: plan,
                      subscription_expires_at:
                        DateTime.from_unix!(subscription.current_period_end)
                    })

                  {:error, _} ->
                    Accounts.update_user_subscription(user, %{subscription_status: "active"})
                end

              _ ->
                Accounts.update_user_subscription(user, %{subscription_status: "active"})
            end
        end

      _ ->
        {:ok, :ignored}
    end
  end

  defp handle_subscription_updated(subscription) do
    case Accounts.get_user_by_stripe_customer_id(subscription.customer) do
      nil ->
        {:ok, :not_found}

      user ->
        status = to_string(subscription.status)
        plan = plan_from_price_id(subscription)

        Accounts.update_user_subscription(user, %{
          subscription_status: status,
          subscription_plan: plan,
          subscription_expires_at: DateTime.from_unix!(subscription.current_period_end)
        })
    end
  end

  defp handle_subscription_deleted(subscription) do
    case Accounts.get_user_by_stripe_customer_id(subscription.customer) do
      nil ->
        {:ok, :not_found}

      user ->
        Accounts.update_user_subscription(user, %{
          subscription_status: "free",
          subscription_plan: nil,
          subscription_expires_at: nil
        })
    end
  end

  defp handle_payment_failed(%{customer: customer_id}) do
    case Accounts.get_user_by_stripe_customer_id(customer_id) do
      nil ->
        {:ok, :not_found}

      user ->
        Accounts.update_user_subscription(user, %{subscription_status: "past_due"})
    end
  end

  defp plan_from_price_id(subscription) do
    prices = Application.get_env(:chat_app, :stripe_prices, %{})

    price_id =
      case subscription do
        %{items: %{data: [%{price: %{id: id}} | _]}} -> id
        _ -> nil
      end

    cond do
      price_id == prices[:pro_monthly] -> "pro_monthly"
      price_id == prices[:pro_annual] -> "pro_annual"
      true -> "pro"
    end
  end

  defp base_url do
    Application.get_env(:chat_app, ChatAppWeb.Endpoint)[:url][:host]
    |> then(fn host -> "https://#{host}" end)
  end
end
