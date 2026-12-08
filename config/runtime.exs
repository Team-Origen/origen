import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# Evaluation only: the second flag records the operator's completed isolation
# check; it cannot establish whether a database actually contains real patients.
config :origen, :academic_patient_access,
  enabled: System.get_env("ORIGEN_ACADEMIC_PATIENT_ACCESS_ENABLED") == "true",
  isolated_fictional_data_confirmed:
    System.get_env("ORIGEN_ACADEMIC_ISOLATED_FICTIONAL_DATA_CONFIRMED") == "true",
  public_origin: System.get_env("ORIGEN_ACADEMIC_PUBLIC_ORIGIN"),
  local_development:
    config_env() == :dev and
      System.get_env("ORIGEN_ACADEMIC_LOCAL_PATIENT_ACCESS_ENABLED") == "true"

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/origen start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :origen, OrigenWeb.Endpoint, server: true
end

local_bootstrap? =
  config_env() == :dev and Application.get_env(:origen, :bootstrap_admin_profile) == :local and
    Application.get_env(:origen, :bootstrap_admin_local_enabled) == true and
    match?(%{enabled: true}, Application.get_env(:origen, :bootstrap_admin_local))

if local_bootstrap? do
  config :origen, OrigenWeb.Endpoint, http: false, server: false
else
  config :origen, OrigenWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))]
end

config :origen,
       :bootstrap_admin_enabled,
       config_env() != :prod and System.get_env("ORIGEN_BOOTSTRAP_ADMIN_ENABLED") == "true"

# Academic demo mode (see Origen.AcademicDemo): internal staff sign in and activate
# with email and password only, without TOTP. This is a deliberate security gap for
# a demo with fictitious data; only the Render demo instance sets the variable.
config :origen,
       :academic_demo_password_only,
       System.get_env("ORIGEN_ACADEMIC_DEMO_PASSWORD_ONLY") == "true"

# Delivery requires an explicitly validated staging capability map. Runtime
# configuration remains disabled until a later provider integration supplies it.
config :origen, :bootstrap_admin_delivery, %{enabled: false}

if migration_database_url = System.get_env("ORIGEN_MIGRATION_DATABASE_URL") do
  config :origen, Origen.MigrationRepo, url: migration_database_url
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :origen, OrigenWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$",
        # Gettext translations
        ~r"priv/gettext/.*\.po$",
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/origen_web/router\.ex$",
        ~r"lib/origen_web/(controllers|live|components)/.*\.(ex|heex)$"
      ]
    ]
end

if config_env() == :prod do
  config :origen,
    bootstrap_admin_enabled: false,
    bootstrap_admin_profile: :staging,
    bootstrap_admin_local_enabled: false,
    bootstrap_admin_local: %{enabled: false},
    bootstrap_admin_delivery: %{enabled: false}

  if verifier_key =
       System.get_env("ORIGEN_VERIFIER_KEY") || System.get_env("BOOTSTRAP_ADMIN_VERIFIER_KEY") do
    config :origen, bootstrap_admin_verifier_key: verifier_key
  end

  if totp_key = System.get_env("ORIGEN_TOTP_KEY") || System.get_env("BOOTSTRAP_ADMIN_TOTP_KEY") do
    config :origen,
      totp_keyring: %{
        active: %{tag: "seed.prod.v1", key: totp_key},
        retired: []
      }
  end

  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  # The web service reaches Render Postgres over the private network without TLS.
  # Set DATABASE_SSL=true when connecting from outside (Render's external URL
  # requires TLS); Postgrex then verifies the certificate and hostname.
  config :origen, Origen.Repo,
    ssl: System.get_env("DATABASE_SSL") in ~w(true 1),
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # Render exposes the public hostname as RENDER_EXTERNAL_HOSTNAME; PHX_HOST
  # still wins when a custom domain is configured.
  host =
    System.get_env("PHX_HOST") || System.get_env("RENDER_EXTERNAL_HOSTNAME") || "example.com"

  config :origen, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :origen, OrigenWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :origen, OrigenWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :origen, OrigenWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :origen, Origen.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://swoosh.hexdocs.pm/Swoosh.html#module-installation for details.
end

# Patient-only delivery; the shared staff mailer remains independent.
if config_env() == :prod do
  # Patient access uses Gmail API/OAuth over HTTPS; other mailers remain unchanged.
  # Missing credentials, sender or public hostname prevent a misconfigured boot.
  # See docs/deployment/PATIENT_EMAIL.md before deploying this revision.
  required = fn name ->
    value = System.get_env(name)

    if is_nil(value) or String.trim(value) == "" do
      raise "#{name} is required for patient email delivery"
    end

    String.trim(value)
  end

  public_domain? = fn value ->
    is_binary(value) and
      Regex.match?(~r/\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z/i, value) and
      not Regex.match?(
        ~r/(\A|\.)(localhost|local|test|invalid|example|example\.(com|org|net))\z/i,
        value
      )
  end

  host = System.get_env("PHX_HOST") || System.get_env("RENDER_EXTERNAL_HOSTNAME")

  unless public_domain?.(host) do
    raise "PHX_HOST or RENDER_EXTERNAL_HOSTNAME must be a public hostname for patient email delivery"
  end

  client_id = required.("ORIGEN_PATIENT_GMAIL_CLIENT_ID")
  client_secret = required.("ORIGEN_PATIENT_GMAIL_CLIENT_SECRET")
  refresh_token = required.("ORIGEN_PATIENT_GMAIL_REFRESH_TOKEN")
  sender = required.("ORIGEN_PATIENT_EMAIL_FROM")

  valid_sender? =
    case String.split(sender, "@") do
      [local, domain] ->
        Regex.match?(~r/\A[a-zA-Z0-9_.+-]+\z/, local) and public_domain?.(domain)

      _ ->
        false
    end

  unless valid_sender? do
    raise "ORIGEN_PATIENT_EMAIL_FROM must be a valid non-placeholder sender"
  end

  config :origen, Origen.PatientAccess.Mailer,
    adapter: Origen.PatientAccess.GmailAdapter,
    client_id: client_id,
    client_secret: client_secret,
    refresh_token: refresh_token

  config :origen, :patient_access_email, from: sender
end
