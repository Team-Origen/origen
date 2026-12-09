defmodule Origen.BootstrapAdmin.Account do
  @moduledoc "Account-side orchestration for the administrator invitation lifecycle."

  alias Origen.BootstrapAdmin.Delivery
  alias Origen.{Repo, Sessions}

  @spec issue_first(map()) :: {:ok, map()} | {:error, atom()}
  def issue_first(%{verifier_key: key} = options)
      when is_binary(key) and byte_size(key) >= 32 do
    issued_by_ref = Map.get(options, :issued_by_ref)

    Repo.transaction(fn ->
      Repo.query!("SELECT id FROM admin_bootstrap_controls WHERE id = 1 FOR UPDATE")

      if administrator_exists?(), do: Repo.rollback(:administrator_exists)

      invitation = Delivery.create_invitation(nil, key, issued_by_ref, :bootstrap_admin)

      if approval = options[:approval],
        do: Delivery.append_approval!(invitation.invitation_id, approval)

      invitation
    end)
    |> unwrap_transaction()
  end

  def issue_first(_options), do: {:error, :invalid_verifier_key}

  @spec issue_additional(map()) :: {:ok, map()} | {:error, atom()}
  def issue_additional(%{verifier_key: key, issued_by_ref: issuer})
      when is_binary(key) and byte_size(key) >= 32 do
    Repo.transaction(fn ->
      Repo.query!("SELECT id FROM admin_bootstrap_controls WHERE id = 1 FOR UPDATE")

      unless administrator_exists?(), do: Repo.rollback(:administrator_missing)

      Delivery.create_invitation(nil, key, issuer, :additional_admin)
    end)
    |> unwrap_transaction()
  end

  @spec recover(integer(), map()) :: {:ok, map()} | {:error, atom()}
  def recover(account_id, %{verifier_key: key, issued_by_ref: issuer})
      when is_integer(account_id) and is_binary(key) and byte_size(key) >= 32 do
    Repo.transaction(fn ->
      case lock_administrator(account_id) do
        [["active"]] ->
          Repo.query!(
            """
            UPDATE internal_accounts
            SET state = 'pending_activation', password_hash = NULL, totp_secret = NULL,
                totp_last_period = NULL, activated_at = NULL, updated_at = clock_timestamp()
            WHERE id = $1
            """,
            [account_id]
          )

          Sessions.terminate_all_sessions(account_id)
          revoke_invitations!(account_id)
          Delivery.create_invitation(account_id, key, issuer, :administrator_recovery)

        [] ->
          Repo.rollback(:account_not_found)

        _state ->
          Repo.rollback(:administrator_not_active)
      end
    end)
    |> unwrap_transaction()
  end

  @spec reissue_first(integer(), map()) :: {:ok, map()} | {:error, atom()}
  def reissue_first(account_id, %{verifier_key: key} = options)
      when is_integer(account_id) and is_binary(key) and byte_size(key) >= 32 do
    issued_by_ref = Map.get(options, :issued_by_ref)

    Repo.transaction(fn ->
      case lock_administrator(account_id) do
        [["pending_activation"]] ->
          revoke_invitations!(account_id)

          invitation =
            Delivery.create_invitation(account_id, key, issued_by_ref, :invitation_reissue)

          if approval = options[:approval],
            do: Delivery.append_approval!(invitation.invitation_id, approval)

          invitation

        [["active"]] ->
          Repo.rollback(:administrator_active)

        [["deactivated"]] ->
          Repo.rollback(:administrator_not_active)

        [] ->
          Repo.rollback(:account_not_found)
      end
    end)
    |> unwrap_transaction()
  end

  def reissue_first(account_id, %{verifier_key: key})
      when is_integer(account_id) and is_binary(key),
      do: {:error, :invalid_verifier_key}

  def reissue_first(_account_id, _options), do: {:error, :invalid_request}

  defp lock_administrator(account_id) do
    Repo.query!(
      "SELECT state FROM internal_accounts WHERE id = $1 AND role = 'administrator' FOR UPDATE",
      [account_id]
    ).rows
  end

  defp revoke_invitations!(account_id) do
    Repo.query!(
      """
      UPDATE internal_account_invitations
      SET revoked_at = clock_timestamp()
      WHERE account_id = $1 AND consumed_at IS NULL AND revoked_at IS NULL
      """,
      [account_id]
    )
  end

  defp administrator_exists? do
    Repo.query!("SELECT 1 FROM internal_accounts WHERE role = 'administrator' LIMIT 1").rows != []
  end

  defp unwrap_transaction({:ok, result}), do: {:ok, result}
  defp unwrap_transaction({:error, reason}), do: {:error, reason}
end
