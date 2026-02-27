defmodule ChatApp.Uploads do
  @moduledoc """
  File upload abstraction supporting local storage (dev) and S3 (prod).

  Config:
    config :chat_app, :upload_adapter, :local  # or :s3
    config :chat_app, :s3_bucket, "my-bucket"
    config :chat_app, :cdn_host, "cdn.example.com"
  """

  @doc """
  Store a file from a local path to the given destination key.

  Returns `{:ok, public_url}` or `{:error, reason}`.
  """
  def store(source_path, dest_key, content_type \\ "application/octet-stream") do
    case adapter() do
      :s3 -> store_s3(source_path, dest_key, content_type)
      _ -> store_local(source_path, dest_key)
    end
  end

  @doc """
  Returns the public URL for a stored file key.
  """
  def url(key) do
    case adapter() do
      :s3 -> s3_url(key)
      _ -> local_url(key)
    end
  end

  # Local storage — writes to priv/static/uploads/

  defp store_local(source_path, dest_key) do
    dest = local_path(dest_key)
    File.mkdir_p!(Path.dirname(dest))
    File.cp!(source_path, dest)
    {:ok, local_url(dest_key)}
  end

  defp local_path(key) do
    Path.join([:code.priv_dir(:chat_app), "static", "uploads", key])
  end

  defp local_url(key) do
    "/uploads/#{key}"
  end

  # S3 storage

  defp store_s3(source_path, dest_key, content_type) do
    bucket = Application.get_env(:chat_app, :s3_bucket)
    body = File.read!(source_path)

    case ExAws.S3.put_object(bucket, dest_key, body, content_type: content_type)
         |> ExAws.request() do
      {:ok, _} -> {:ok, s3_url(dest_key)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp s3_url(key) do
    case Application.get_env(:chat_app, :cdn_host) do
      nil ->
        bucket = Application.get_env(:chat_app, :s3_bucket)
        region = Application.get_env(:ex_aws, :region, "us-east-1")
        "https://#{bucket}.s3.#{region}.amazonaws.com/#{key}"

      cdn_host ->
        "https://#{cdn_host}/#{key}"
    end
  end

  defp adapter do
    Application.get_env(:chat_app, :upload_adapter, :local)
  end
end
