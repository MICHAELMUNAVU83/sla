defmodule SlaWeb.UserLive.Settings do
  use SlaWeb, :live_view

  alias Sla.{Accounts, BetaSigma, Tracker}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="text-center">
        <.header>
          Account Settings
          <:subtitle>Manage your account email address and password settings</:subtitle>
        </.header>
      </div>

      <.form for={@email_form} id="email_form" phx-submit="update_email" phx-change="validate_email">
        <.input
          field={@email_form[:email]}
          type="email"
          label="Email"
          autocomplete="username"
          spellcheck="false"
          required
        />
        <.button variant="primary" phx-disable-with="Changing...">Change Email</.button>
      </.form>

      <div class="divider" />

      <.form
        for={@notification_form}
        id="notification-preferences-form"
        phx-submit="update_notifications"
        class="form-card"
      >
        <h2 class="section-title">Notifications</h2>
        <.input field={@notification_form[:in_app]} type="checkbox" label="In-app notifications" />
        <.input field={@notification_form[:email]} type="checkbox" label="Daily email digest" />
        <.button class="btn-primary">Save notification preferences</.button>
      </.form>

      <div class="divider" />

      <section id="beta-sigma-connection" class="form-card">
        <h2 class="section-title">Beta Sigma</h2>
        <%= if @beta_sigma_connected_at do %>
          <p id="beta-sigma-connected" class="text-sm text-slate-600">
            <.icon name="hero-check-circle" class="size-4 text-emerald-600" />
            Connected since {Calendar.strftime(@beta_sigma_connected_at, "%d %b %Y")}.
            You can clock in and send documents to Beta Sigma from this app.
          </p>
          <div class="mt-4 flex flex-wrap gap-2">
            <button
              id="open-beta-sigma-connect"
              type="button"
              phx-click={show_modal("beta-sigma-connect-modal")}
              class="btn-secondary"
            >
              Change token
            </button>
            <button
              id="disconnect-beta-sigma"
              type="button"
              phx-click="disconnect_beta_sigma"
              data-confirm="Disconnect Beta Sigma? You can connect again with a token at any time."
              class="btn-secondary"
            >
              Disconnect
            </button>
          </div>
        <% else %>
          <p class="text-sm text-slate-600">
            Connect your Beta Sigma account to clock in and send documents to Beta Sigma from here.
          </p>
          <button
            id="open-beta-sigma-connect"
            type="button"
            phx-click={show_modal("beta-sigma-connect-modal")}
            class="btn-primary mt-4"
          >
            <.icon name="hero-link" class="size-4" /> Connect Beta Sigma
          </button>
        <% end %>
      </section>

      <.modal
        id="beta-sigma-connect-modal"
        title="Connect Beta Sigma"
        subtitle="Use a token from your Beta Sigma account."
      >
        <ol class="mb-4 list-decimal space-y-1 pl-5 text-sm text-slate-600">
          <li>
            Sign in to
            <a
              href={@beta_sigma_url <> "/users/settings"}
              target="_blank"
              class="font-semibold underline"
            >
              Beta Sigma
            </a>
            and open Account settings.
          </li>
          <li>Under Connected apps, type a name such as SLA and press Create token.</li>
          <li>Press Copy, then paste the token below.</li>
        </ol>
        <.form
          for={@beta_sigma_form}
          id="beta-sigma-connect-form"
          phx-submit="connect_beta_sigma"
          class="modal-form"
        >
          <.input
            field={@beta_sigma_form[:token]}
            type="password"
            label="Beta Sigma token"
            placeholder="bs_…"
            autocomplete="off"
            required
          />
          <p :if={@beta_sigma_error} id="beta-sigma-connect-error" class="text-sm text-rose-700">
            {@beta_sigma_error}
          </p>
          <div class="form-actions">
            <button
              type="button"
              class="btn-secondary"
              phx-click={hide_modal("beta-sigma-connect-modal")}
            >Cancel</button>
            <.button id="save-beta-sigma-token" class="btn-primary" phx-disable-with="Checking…">Connect</.button>
          </div>
        </.form>
      </.modal>

      <div class="divider" />

      <.form
        for={@password_form}
        id="password_form"
        action={~p"/users/update-password"}
        method="post"
        phx-change="validate_password"
        phx-submit="update_password"
        phx-trigger-action={@trigger_submit}
      >
        <input
          name={@password_form[:email].name}
          type="hidden"
          id="hidden_user_email"
          spellcheck="false"
          value={@current_email}
        />
        <.input
          field={@password_form[:password]}
          type="password"
          label="New password"
          autocomplete="new-password"
          spellcheck="false"
          required
        />
        <.input
          field={@password_form[:password_confirmation]}
          type="password"
          label="Confirm new password"
          autocomplete="new-password"
          spellcheck="false"
        />
        <.button variant="primary" phx-disable-with="Saving...">
          Save Password
        </.button>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    socket =
      case Accounts.update_user_email(socket.assigns.current_scope.user, token) do
        {:ok, _user} ->
          put_flash(socket, :info, "Email changed successfully.")

        {:error, _} ->
          put_flash(socket, :error, "Email change link is invalid or it has expired.")
      end

    {:ok, push_navigate(socket, to: ~p"/users/settings")}
  end

  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    email_changeset = Accounts.change_user_email(user, %{}, validate_unique: false)
    password_changeset = Accounts.change_user_password(user, %{}, hash_password: false)

    socket =
      socket
      |> assign(:current_email, user.email)
      |> assign(:email_form, to_form(email_changeset))
      |> assign(:password_form, to_form(password_changeset))
      |> assign(:notification_form, to_form(user.notification_preferences, as: :notifications))
      |> assign(:trigger_submit, false)
      |> assign(:beta_sigma_connected_at, user.beta_sigma_connected_at)
      |> assign(:beta_sigma_form, to_form(%{"token" => ""}, as: :beta_sigma))
      |> assign(:beta_sigma_error, nil)
      |> assign(:beta_sigma_url, Application.get_env(:sla, :beta_sigma)[:base_url])

    {:ok, socket}
  end

  @impl true
  def handle_event("validate_email", params, socket) do
    %{"user" => user_params} = params

    email_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_email(user_params, validate_unique: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, email_form: email_form)}
  end

  def handle_event("update_email", params, socket) do
    %{"user" => user_params} = params
    user = socket.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)

    case Accounts.change_user_email(user, user_params) do
      %{valid?: true} = changeset ->
        Accounts.deliver_user_update_email_instructions(
          Ecto.Changeset.apply_action!(changeset, :insert),
          user.email,
          &url(~p"/users/settings/confirm-email/#{&1}")
        )

        info = "A link to confirm your email change has been sent to the new address."
        {:noreply, socket |> put_flash(:info, info)}

      changeset ->
        {:noreply, assign(socket, :email_form, to_form(changeset, action: :insert))}
    end
  end

  def handle_event("validate_password", params, socket) do
    %{"user" => user_params} = params

    password_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_password(user_params, hash_password: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, password_form: password_form)}
  end

  def handle_event("update_password", params, socket) do
    %{"user" => user_params} = params
    user = socket.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)

    case Accounts.change_user_password(user, user_params) do
      %{valid?: true} = changeset ->
        {:noreply, assign(socket, trigger_submit: true, password_form: to_form(changeset))}

      changeset ->
        {:noreply, assign(socket, password_form: to_form(changeset, action: :insert))}
    end
  end

  def handle_event("connect_beta_sigma", %{"beta_sigma" => %{"token" => token}}, socket) do
    case BetaSigma.connect(socket.assigns.current_scope.user, token) do
      {:ok, user, account} ->
        {:noreply,
         socket
         |> assign(:beta_sigma_connected_at, user.beta_sigma_connected_at)
         |> assign(:beta_sigma_error, nil)
         |> close_modal("beta-sigma-connect-modal")
         |> put_flash(:info, "Connected to Beta Sigma as #{account["name"] || account["email"]}.")}

      {:error, reason} ->
        {:noreply, assign(socket, :beta_sigma_error, BetaSigma.describe_error(reason))}
    end
  end

  def handle_event("disconnect_beta_sigma", _params, socket) do
    {:ok, _user} = BetaSigma.disconnect(socket.assigns.current_scope.user)

    {:noreply,
     socket
     |> assign(:beta_sigma_connected_at, nil)
     |> put_flash(
       :info,
       "Beta Sigma disconnected. Revoke the token in Beta Sigma if you no longer need it."
     )}
  end

  def handle_event("update_notifications", %{"notifications" => params}, socket) do
    preferences = %{"in_app" => params["in_app"] == "true", "email" => params["email"] == "true"}

    {:ok, user} =
      Tracker.update_notification_preferences(socket.assigns.current_scope.user, preferences)

    {:noreply,
     socket
     |> assign(:notification_form, to_form(user.notification_preferences, as: :notifications))
     |> put_flash(:info, "Notification preferences saved.")}
  end
end
