defmodule ChatApp.Billing.Plans do
  @moduledoc """
  Plan definitions with feature limits for free and Pro tiers.
  """

  @plans %{
    "free" => %{
      name: "Free",
      max_file_size: 8_000_000,
      custom_emoji_per_server: 10,
      max_servers_owned: 3,
      voice_bitrate_max: 96,
      server_insights: false,
      custom_roles: false,
      priority_support: false
    },
    "pro_monthly" => %{
      name: "Pro (Monthly)",
      max_file_size: 50_000_000,
      custom_emoji_per_server: 50,
      max_servers_owned: 10,
      voice_bitrate_max: 384,
      server_insights: true,
      custom_roles: true,
      priority_support: true
    },
    "pro_annual" => %{
      name: "Pro (Annual)",
      max_file_size: 50_000_000,
      custom_emoji_per_server: 50,
      max_servers_owned: 10,
      voice_bitrate_max: 384,
      server_insights: true,
      custom_roles: true,
      priority_support: true
    }
  }

  @doc """
  Returns the plan definition for a given plan key.
  Falls back to "free" for unknown plans.
  """
  def get(plan_key) when is_binary(plan_key) do
    Map.get(@plans, plan_key, @plans["free"])
  end

  def get(_), do: @plans["free"]

  @doc """
  Returns all plan definitions.
  """
  def all, do: @plans

  @doc """
  Returns the limit value for a given plan and key.
  """
  def limit(plan_key, key) do
    get(plan_key)[key]
  end

  @doc """
  Returns true if the plan is a Pro-tier plan.
  """
  def pro?(plan_key) when plan_key in ["pro_monthly", "pro_annual"], do: true
  def pro?(_), do: false
end
