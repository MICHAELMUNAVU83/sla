defmodule Sla.BetaSigma do
  @moduledoc """
  Client for Beta Sigma's group API (`/api/v1`).

  Each person connects their own account: they create a personal API token in
  Beta Sigma (Account settings → Connected apps) and paste it into their SLA
  settings. Every call then runs as them in Beta Sigma, with their own
  permissions, so SLA never sees buckets or employments they could not see by
  signing in there.

  The token is stored encrypted with the endpoint's `secret_key_base`, so a copy
  of the database alone does not reveal it.
  """
  alias Sla.Accounts.User
  alias Sla.Documents.Document
  alias Sla.{Repo, Storage}

  @clock_kinds ~w(clock_in clock_out break_start break_end)
  @salt "beta_sigma_token"

  @doc "Whether the user has connected their Beta Sigma account."
  def connected?(%User{beta_sigma_token: token}), do: is_binary(token)

  @doc """
  Checks `token` against Beta Sigma and, if it works, saves it for `user`.
  Returns `{:ok, user, account}` with the Beta Sigma account it belongs to.
  """
  def connect(%User{} = user, token) when is_binary(token) do
    token = String.trim(token)

    with :ok <- validate_format(token),
         {:ok, %{"user" => account}} <- request_with(token, :get, "/api/v1/me") do
      {:ok, user} =
        user
        |> Ecto.Changeset.change(
          beta_sigma_token: encrypt(token),
          beta_sigma_connected_at: DateTime.utc_now(:second)
        )
        |> Repo.update()

      {:ok, user, account}
    end
  end

  @doc "Forgets the user's token. (Revoke it in Beta Sigma too.)"
  def disconnect(%User{} = user) do
    # Forced, because `user` may be a copy loaded before the token was saved.
    user
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.force_change(:beta_sigma_token, nil)
    |> Ecto.Changeset.force_change(:beta_sigma_connected_at, nil)
    |> Repo.update()
  end

  @doc "The Beta Sigma account the user is connected as."
  def me(%User{} = user) do
    with {:ok, %{"user" => account}} <- request(user, :get, "/api/v1/me"), do: {:ok, account}
  end

  @doc "Knowledge buckets the user may open in Beta Sigma."
  def list_buckets(%User{} = user) do
    with {:ok, %{"buckets" => buckets}} <- request(user, :get, "/api/v1/knowledge/buckets"),
         do: {:ok, buckets}
  end

  @doc "The user's employments with today's clock status."
  def clock_status(%User{} = user) do
    with {:ok, %{"employments" => employments}} <- request(user, :get, "/api/v1/hr/clock"),
         do: {:ok, employments}
  end

  @doc "Records a clocking (`clock_in`, `clock_out`, `break_start`, `break_end`)."
  def clock(%User{} = user, kind, employment_id \\ nil) when kind in @clock_kinds do
    body = %{kind: kind, employment_id: employment_id, idempotency_key: Ecto.UUID.generate()}

    with {:ok, %{"employment" => employment}} <-
           request(user, :post, "/api/v1/hr/clock", json: body),
         do: {:ok, employment}
  end

  @doc """
  Sends the current version of an SLA document into a Beta Sigma knowledge
  bucket, where it is indexed for search and chat.
  """
  def send_document(%User{} = user, %Document{current_version: version} = document, bucket_id)
      when not is_nil(version) do
    with {:ok, body} <- read_file(version.storage_key) do
      payload = %{
        title: document.title,
        filename: version.filename,
        content_type: version.content_type,
        content_base64: Base.encode64(body)
      }

      with {:ok, %{"document" => created}} <-
             request(user, :post, "/api/v1/knowledge/buckets/#{bucket_id}/documents",
               json: payload
             ),
           do: {:ok, created}
    end
  end

  @doc "A sentence for staff explaining an error from this module."
  def describe_error(:not_connected),
    do: "Connect your Beta Sigma account first: open Settings and press Connect Beta Sigma."

  def describe_error(:bad_format),
    do: "That does not look like a Beta Sigma token. It starts with bs_."

  def describe_error("invalid_token"),
    do:
      "Beta Sigma did not accept your token. It may have been revoked. Create a new one in Beta Sigma and connect again in Settings."

  def describe_error(:unreachable), do: "Beta Sigma could not be reached. Try again shortly."

  def describe_error("no_employment"),
    do: "Your Beta Sigma account is not linked to an employment record yet. Ask HR."

  def describe_error("upload_not_allowed"), do: "You are not allowed to add files to that bucket."
  def describe_error("file_too_large"), do: "That file is too large to send (the limit is 7 MB)."
  def describe_error("bucket_not_found"), do: "That bucket no longer exists."
  def describe_error(:file_missing), do: "The file for this document could not be found."
  def describe_error(message) when is_binary(message), do: message
  def describe_error(_other), do: "Something went wrong talking to Beta Sigma."

  defp request(%User{} = user, method, path, opts \\ []) do
    case decrypt(user.beta_sigma_token) do
      {:ok, token} -> request_with(token, method, path, opts)
      :error -> {:error, :not_connected}
    end
  end

  defp request_with(token, method, path, opts \\ []) do
    config = Application.get_env(:sla, :beta_sigma, [])

    [
      method: method,
      base_url: config[:base_url],
      url: path,
      auth: {:bearer, token},
      receive_timeout: 30_000,
      retry: false
    ]
    |> Keyword.merge(Keyword.get(config, :req_options, []))
    |> Keyword.merge(opts)
    |> Req.request()
    |> handle_response()
  end

  defp validate_format("bs_" <> rest) when byte_size(rest) >= 20, do: :ok
  defp validate_format(_token), do: {:error, :bad_format}

  defp encrypt(token), do: Plug.Crypto.encrypt(secret(), @salt, token)

  defp decrypt(nil), do: :error

  defp decrypt(ciphertext) do
    case Plug.Crypto.decrypt(secret(), @salt, ciphertext, max_age: :infinity) do
      {:ok, token} -> {:ok, token}
      _ -> :error
    end
  end

  defp secret, do: SlaWeb.Endpoint.config(:secret_key_base)

  defp handle_response({:ok, %Req.Response{status: status, body: body}}) when status in 200..299,
    do: {:ok, body}

  defp handle_response({:ok, %Req.Response{body: %{"error" => error}}}), do: {:error, error}
  defp handle_response({:ok, %Req.Response{status: status}}), do: {:error, {:http, status}}
  defp handle_response({:error, _exception}), do: {:error, :unreachable}

  defp read_file(key) do
    case Storage.read(key) do
      {:ok, body} ->
        {:ok, body}

      {:error, :remote_storage} ->
        with {:ok, url} <- Storage.url(key),
             {:ok, %Req.Response{status: 200, body: body}} <- Req.get(url, decode_body: false) do
          {:ok, body}
        else
          _ -> {:error, :file_missing}
        end

      _ ->
        {:error, :file_missing}
    end
  end
end
