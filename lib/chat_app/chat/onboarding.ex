defmodule ChatApp.Chat.Onboarding do
  @moduledoc """
  Logic for server community onboarding flows.

  The onboarding_config is a map with:
    - "enabled" => boolean
    - "steps" => list of step maps, each with:
      - "type" => "welcome" | "rules" | "channels" | "roles"
      - "title" => string
      - "description" => string (optional)
  """

  alias ChatApp.Repo
  import Ecto.Changeset

  def needs_onboarding?(server, membership) do
    config = server.onboarding_config || %{}
    enabled = Map.get(config, "enabled", false)
    enabled && !membership.onboarding_completed
  end

  def needs_rules_acceptance?(server, membership) do
    has_rules = is_binary(server.rules_text) and server.rules_text != ""
    has_rules && !membership.rules_accepted
  end

  def accept_rules(membership) do
    membership
    |> change(%{rules_accepted: true, rules_accepted_at: DateTime.utc_now(:second)})
    |> Repo.update()
  end

  def complete_onboarding(membership) do
    membership
    |> change(%{onboarding_completed: true})
    |> Repo.update()
  end

  def onboarding_steps(server) do
    config = server.onboarding_config || %{}
    Map.get(config, "steps", [])
  end
end
