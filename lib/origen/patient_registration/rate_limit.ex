defmodule Origen.PatientRegistration.RateLimit do
  @moduledoc false

  alias Ecto.Adapters.SQL
  alias Origen.Repo

  @origin_limit 20
  @email_limit 3
  @window_seconds 900

  @increment """
  INSERT INTO patient_registration_rate_limits AS limits (bucket, attempts, expires_at)
  VALUES ($1, 1, $2)
  ON CONFLICT (bucket) DO UPDATE
    SET attempts = CASE WHEN limits.expires_at <= $3 THEN 1 ELSE limits.attempts + 1 END,
        expires_at = CASE WHEN limits.expires_at <= $3 THEN $2 ELSE limits.expires_at END
    WHERE limits.expires_at <= $3 OR limits.attempts < $4
  RETURNING attempts
  """

  def allow?(origin, email) when is_tuple(origin) and is_binary(email) do
    now = NaiveDateTime.utc_now()
    expires = NaiveDateTime.add(now, @window_seconds, :second)

    with {:ok, _} <-
           SQL.query(
             Repo,
             "DELETE FROM patient_registration_rate_limits WHERE expires_at <= $1",
             [now],
             log: false
           ),
         true <- increment?(:origin, origin, @origin_limit, now, expires) do
      increment?(:email, email, @email_limit, now, expires)
    else
      _ -> false
    end
  end

  def allow?(_origin, _email), do: false

  defp increment?(scope, value, limit, now, expires) do
    secret = OrigenWeb.Endpoint.config(:secret_key_base)
    bucket = :crypto.mac(:hmac, :sha256, secret, :erlang.term_to_binary({scope, value}))

    match?(
      {:ok, %{num_rows: 1}},
      SQL.query(Repo, @increment, [bucket, expires, now, limit], log: false)
    )
  end
end
