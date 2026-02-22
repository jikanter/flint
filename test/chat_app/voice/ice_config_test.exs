defmodule ChatApp.Voice.IceConfigTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.IceConfig

  describe "ice_servers/0" do
    test "returns STUN-only when TURN is not configured" do
      servers = IceConfig.ice_servers()
      assert is_list(servers)
      assert length(servers) >= 1

      assert Enum.any?(servers, fn s ->
               s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "stun:"))
             end)
    end

    test "returns STUN + TURN when TURN is configured" do
      servers =
        IceConfig.ice_servers(
          turn_host: "turn.example.com",
          turn_port: 3478,
          turn_secret: "testsecret"
        )

      stun =
        Enum.find(servers, fn s ->
          s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "stun:"))
        end)

      turn =
        Enum.find(servers, fn s ->
          s.urls |> List.wrap() |> Enum.any?(&String.starts_with?(&1, "turn:"))
        end)

      assert stun
      assert turn
      assert is_binary(turn.username)
      assert is_binary(turn.credential)
    end
  end

  describe "client_ice_servers/0" do
    test "returns JSON-serializable format for browser" do
      servers = IceConfig.client_ice_servers()
      assert is_list(servers)

      for server <- servers do
        assert Map.has_key?(server, :urls)
      end
    end
  end

  describe "generate_turn_credentials/1" do
    test "generates time-limited credentials from shared secret" do
      {username, credential} = IceConfig.generate_turn_credentials("mysecret")
      assert is_binary(username)
      assert is_binary(credential)
      assert String.contains?(username, ":")
    end
  end
end
