defmodule ChatApp.ContentScanner do
  @moduledoc """
  ClamAV TCP client for scanning uploaded file content.
  Uses the INSTREAM protocol to send file data to clamd.
  Gracefully degrades if ClamAV is unavailable.
  """

  @chunk_size 2048
  @timeout 30_000

  @doc """
  Scan binary data for malware via ClamAV.
  Returns {:ok, :clean}, {:ok, :scan_unavailable}, or {:error, :infected, threat_name}.
  """
  def scan(data) when is_binary(data) do
    host = Application.get_env(:chat_app, :clamd_host, "localhost")
    port = Application.get_env(:chat_app, :clamd_port, 3310)

    case :gen_tcp.connect(to_charlist(host), port, [:binary, active: false], @timeout) do
      {:ok, socket} ->
        try do
          scan_instream(socket, data)
        after
          :gen_tcp.close(socket)
        end

      {:error, _reason} ->
        # ClamAV not available — graceful degradation
        {:ok, :scan_unavailable}
    end
  end

  def scan(_), do: {:ok, :scan_unavailable}

  defp scan_instream(socket, data) do
    # Send INSTREAM command
    :ok = :gen_tcp.send(socket, "zINSTREAM\0")

    # Send data in chunks
    chunks = chunk_data(data)

    Enum.each(chunks, fn chunk ->
      size = byte_size(chunk)
      :gen_tcp.send(socket, <<size::unsigned-big-integer-size(32)>> <> chunk)
    end)

    # Send zero-length chunk to signal end of stream
    :gen_tcp.send(socket, <<0::unsigned-big-integer-size(32)>>)

    # Read response
    case :gen_tcp.recv(socket, 0, @timeout) do
      {:ok, response} ->
        parse_response(response)

      {:error, _} ->
        {:ok, :scan_unavailable}
    end
  end

  defp chunk_data(data) do
    chunk_data(data, [])
  end

  defp chunk_data(<<chunk::binary-size(@chunk_size), rest::binary>>, acc) do
    chunk_data(rest, [chunk | acc])
  end

  defp chunk_data(<<>>, acc), do: Enum.reverse(acc)
  defp chunk_data(remainder, acc), do: Enum.reverse([remainder | acc])

  defp parse_response(response) do
    response = String.trim_trailing(response, "\0")

    cond do
      String.contains?(response, "OK") ->
        {:ok, :clean}

      String.contains?(response, "FOUND") ->
        # Format: "stream: ThreatName FOUND"
        threat =
          response
          |> String.replace(~r/^stream:\s*/, "")
          |> String.replace(~r/\s*FOUND\s*$/, "")
          |> String.trim()

        {:error, :infected, threat}

      true ->
        {:ok, :scan_unavailable}
    end
  end
end
