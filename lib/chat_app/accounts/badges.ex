defmodule ChatApp.Accounts.Badges do
  @moduledoc """
  Badge definitions and utility functions.
  Badges are string identifiers stored in the user's badges array.
  """

  @badges %{
    "early_adopter" => %{
      name: "Early Adopter",
      icon: "🌟",
      description: "Joined during early access"
    },
    "pro" => %{name: "Pro Subscriber", icon: "💎", description: "Active Pro subscription"},
    "verified" => %{name: "Verified", icon: "✓", description: "Verified account"},
    "moderator" => %{name: "Moderator", icon: "🛡️", description: "Platform moderator"},
    "bug_hunter" => %{name: "Bug Hunter", icon: "🐛", description: "Found and reported bugs"},
    "contributor" => %{name: "Contributor", icon: "🔧", description: "Open source contributor"},
    "creator" => %{name: "Creator", icon: "🎨", description: "Content creator"},
    "partner" => %{name: "Partner", icon: "🤝", description: "Flint partner"},
    "booster" => %{name: "Server Booster", icon: "🚀", description: "Server booster"},
    "staff" => %{name: "Staff", icon: "🔥", description: "Flint staff member"}
  }

  def all, do: @badges

  def get(badge_id), do: Map.get(@badges, badge_id)

  def valid?(badge_id), do: Map.has_key?(@badges, badge_id)

  def badge_ids, do: Map.keys(@badges)
end
