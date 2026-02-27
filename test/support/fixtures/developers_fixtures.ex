defmodule ChatApp.DevelopersFixtures do
  @moduledoc """
  Test helpers for creating entities via the `ChatApp.Developers` context.
  """

  alias ChatApp.Developers

  def api_token_fixture(user, attrs \\ %{}) do
    attrs =
      Enum.into(attrs, %{
        name: "test-token-#{System.unique_integer([:positive])}",
        scopes: ["read", "write"]
      })

    {:ok, encoded_token, api_token} = Developers.create_api_token(user, attrs)
    {encoded_token, api_token}
  end
end
