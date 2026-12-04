defmodule Origen.PatientAccess.GmailAdapter do
  @moduledoc """
  Patient-only Gmail transport with one OAuth refresh before each delivery.

  Swoosh's Gmail adapter builds the MIME message using Mail. Credentials and
  provider responses never become public error values. There is no token cache,
  automatic retry, or boot-time request; ambiguous delivery must not be resent.
  """

  @behaviour Swoosh.Adapter

  @token_url "https://oauth2.googleapis.com/token"
  @http_options [
    retry: false,
    redirect: false,
    receive_timeout: 5_000,
    connect_options: [timeout: 5_000]
  ]

  @impl true
  def validate_config(config) do
    unless Enum.all?([:client_id, :client_secret, :refresh_token], fn key ->
             value = config[key]
             is_binary(value) and String.trim(value) != ""
           end) do
      # Swoosh's default validation inspects the whole config, including secrets.
      raise ArgumentError, "patient Gmail OAuth credentials are required"
    end

    :ok
  end

  @impl true
  def validate_dependency, do: Swoosh.Adapters.Gmail.validate_dependency()

  @impl true
  def deliver(%Swoosh.Email{} = email, config) do
    validate_config(config)

    with {:ok, token} <- refresh(config) do
      send_message(email, token)
    end
  end

  defp refresh(config) do
    options =
      config
      |> Keyword.get(:oauth_client_options, [])
      |> Keyword.merge(@http_options)
      |> Keyword.merge(
        url: @token_url,
        form: [
          client_id: config[:client_id],
          client_secret: config[:client_secret],
          refresh_token: config[:refresh_token],
          grant_type: "refresh_token"
        ]
      )

    case Req.post(options) do
      {:ok,
       %Req.Response{
         status: 200,
         body: %{"access_token" => token, "token_type" => "Bearer", "expires_in" => expires_in}
       }}
      when is_binary(token) and is_integer(expires_in) and expires_in > 0 ->
        if Regex.match?(~r/\A[\x21-\x7E]+\z/, token),
          do: {:ok, token},
          else: {:error, :oauth_refresh_failed}

      _ ->
        {:error, :oauth_refresh_failed}
    end
  rescue
    _ -> {:error, :oauth_refresh_failed}
  catch
    :exit, _ -> {:error, :oauth_refresh_failed}
  end

  defp send_message(email, token) do
    options = Keyword.merge(email.private[:client_options] || [], @http_options)
    email = Swoosh.Email.put_private(email, :client_options, options)

    # Pass only the short-lived access token, not refresh credentials or URLs.
    case Swoosh.Adapters.Gmail.deliver(email, access_token: token) do
      {:ok, %{id: id}} when is_binary(id) and byte_size(id) > 0 -> {:ok, %{id: id}}
      _ -> {:error, :gmail_delivery_failed}
    end
  rescue
    _ -> {:error, :gmail_delivery_failed}
  catch
    :exit, _ -> {:error, :gmail_delivery_failed}
  end
end
