defmodule SlaWeb.BetaSigmaLiveTest do
  use SlaWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import Sla.AccountsFixtures
  alias Sla.{BetaSigma, Clients, Documents, Repo}

  @token "bs_" <> String.duplicate("a", 43)

  setup %{conn: conn} do
    user =
      user_fixture(%{name: "Group Partner", role: "partner"})
      |> Ecto.Changeset.change(
        totp_secret: NimbleTOTP.secret(),
        totp_enabled_at: DateTime.utc_now(:second)
      )
      |> Repo.update!()

    %{conn: log_in_user(conn, user), user: user}
  end

  # A fake Beta Sigma that only accepts @token, and reports every call.
  defp stub_beta_sigma(test_pid) do
    Req.Test.stub(BetaSigma, fn conn ->
      ["Bearer " <> token] = Plug.Conn.get_req_header(conn, "authorization")
      send(test_pid, {:beta_sigma, conn.method, conn.request_path})

      case {token, conn.method, conn.request_path} do
        {token, _, _} when token != @token ->
          conn |> Plug.Conn.put_status(401) |> Req.Test.json(%{error: "invalid_token"})

        {_, "GET", "/api/v1/me"} ->
          Req.Test.json(conn, %{user: %{name: "Group Partner", email: "partner@group.test"}})

        {_, "GET", "/api/v1/hr/clock"} ->
          Req.Test.json(conn, %{
            employments: [%{id: 7, label: "Advocate", status: "clocked_out", worked_minutes: 0}]
          })

        {_, "POST", "/api/v1/hr/clock"} ->
          Req.Test.json(conn, %{employment: %{id: 7, status: "clocked_in"}})

        {_, "GET", "/api/v1/knowledge/buckets"} ->
          Req.Test.json(conn, %{
            buckets: [
              %{id: 3, name: "Precedents", company: %{name: "SLA"}, capabilities: ["upload"]}
            ]
          })

        {_, "POST", "/api/v1/knowledge/buckets/3/documents"} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          send(test_pid, {:uploaded, Jason.decode!(body)})

          conn
          |> Plug.Conn.put_status(201)
          |> Req.Test.json(%{document: %{id: 1, status: "pending"}})
      end
    end)
  end

  defp connect!(user) do
    {:ok, user, _account} = BetaSigma.connect(user, @token)
    user
  end

  test "asks people who have not connected to do so", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/beta-sigma")
    assert has_element?(view, "#go-connect-beta-sigma")
    refute has_element?(view, "#beta-sigma-clock")
  end

  test "connects from settings with a valid token and refuses a bad one", %{
    conn: conn,
    user: user
  } do
    stub_beta_sigma(self())
    {:ok, view, _html} = live(conn, ~p"/users/settings")
    assert has_element?(view, "#open-beta-sigma-connect")

    view
    |> form("#beta-sigma-connect-form", beta_sigma: %{token: "bs_" <> String.duplicate("z", 43)})
    |> render_submit()

    assert has_element?(view, "#beta-sigma-connect-error")
    refute BetaSigma.connected?(Repo.reload!(user))

    view |> form("#beta-sigma-connect-form", beta_sigma: %{token: @token}) |> render_submit()
    assert has_element?(view, "#beta-sigma-connected")

    stored = Repo.reload!(user)
    assert BetaSigma.connected?(stored)
    refute stored.beta_sigma_token == @token, "token must be stored encrypted"

    view |> element("#disconnect-beta-sigma") |> render_click()
    refute BetaSigma.connected?(Repo.reload!(user))
  end

  test "shows the workspace and clocks in with the person's token", %{conn: conn, user: user} do
    stub_beta_sigma(self())
    connect!(user)

    {:ok, view, _html} = live(conn, ~p"/beta-sigma")
    assert render(view) =~ "partner@group.test"
    assert has_element?(view, "#bucket-3")

    view |> element("#clock_in-7") |> render_click()
    assert_received {:beta_sigma, "POST", "/api/v1/hr/clock"}
  end

  test "sends a document into a knowledge bucket", %{conn: conn, user: user} do
    stub_beta_sigma(self())
    user = connect!(user)
    {:ok, client} = Clients.create_client(%{type: "individual", name: "Bucket Client"})
    path = Path.join(System.tmp_dir!(), "sla-bs-#{System.unique_integer([:positive])}.txt")
    File.write!(path, "precedent text")

    {:ok, document} =
      Documents.create_document(
        user,
        %{
          title: "Precedent",
          client_id: client.id,
          category_id: hd(Documents.list_categories()).id
        },
        Documents.upload_from_path(path, %{
          client_name: "precedent.txt",
          client_type: "text/plain"
        })
      )

    {:ok, view, _html} = live(conn, ~p"/documents/#{document}")
    view |> element("#open-beta-sigma-send") |> render_click()
    view |> form("#beta-sigma-send-form", beta_sigma: %{bucket_id: "3"}) |> render_submit()

    assert_received {:uploaded, %{"filename" => "precedent.txt", "content_base64" => encoded}}
    assert Base.decode64!(encoded) == "precedent text"
  end
end
