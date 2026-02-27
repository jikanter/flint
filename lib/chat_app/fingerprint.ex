defmodule ChatApp.Fingerprint do
  @moduledoc """
  Client-side fingerprint storage and ban evasion detection.
  Fingerprint hashes are collected from canvas/WebGL on the client side.
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Accounts.User
  alias ChatApp.Chat.Ban

  @doc """
  Stores a fingerprint hash for a user.
  """
  def store_fingerprint(%User{} = user, fingerprint_hash) when is_binary(fingerprint_hash) do
    user
    |> Ecto.Changeset.change(%{fingerprint_hash: fingerprint_hash})
    |> Repo.update()
  end

  @doc """
  Checks if a fingerprint hash matches any banned user in a server.
  Returns true if the fingerprint belongs to a banned user.
  """
  def matches_banned_user?(fingerprint_hash, server_id) when is_binary(fingerprint_hash) do
    from(b in Ban,
      join: u in User,
      on: u.id == b.user_id,
      where: b.server_id == ^server_id and u.fingerprint_hash == ^fingerprint_hash
    )
    |> Repo.exists?()
  end

  def matches_banned_user?(_, _), do: false
end
