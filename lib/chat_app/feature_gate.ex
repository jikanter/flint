defmodule ChatApp.FeatureGate do
  @moduledoc """
  Feature gating based on user subscription status and plan.

  ## Usage

      FeatureGate.allowed?(user, :server_insights)
      FeatureGate.limit(user, :max_file_size)
      FeatureGate.check(user, :server_insights)
  """

  alias ChatApp.Billing.Plans
  alias ChatApp.Accounts.User

  @doc """
  Returns true if the user's plan allows the given feature.
  """
  def allowed?(%User{} = user, feature) do
    plan = effective_plan(user)
    Plans.limit(plan, feature) == true
  end

  @doc """
  Returns the numeric or boolean limit for a feature based on the user's plan.
  """
  def limit(%User{} = user, key) do
    plan = effective_plan(user)
    Plans.limit(plan, key)
  end

  @doc """
  Returns `:ok` if allowed, `{:error, :upgrade_required}` if not.
  """
  def check(%User{} = user, feature) do
    if allowed?(user, feature) do
      :ok
    else
      {:error, :upgrade_required}
    end
  end

  @doc """
  Returns true if the user is on any Pro plan with active subscription.
  """
  def pro?(%User{} = user) do
    user.subscription_status in ["active", "trialing"] and
      Plans.pro?(user.subscription_plan)
  end

  defp effective_plan(%User{subscription_status: status, subscription_plan: plan})
       when status in ["active", "trialing"] and not is_nil(plan) do
    plan
  end

  defp effective_plan(_user), do: "free"
end
