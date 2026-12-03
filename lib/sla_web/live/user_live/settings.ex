defmodule SlaWeb.UserLive.Settings do
  use SlaWeb, :live_view

  alias Sla.{Accounts, BetaSigma, Tracker}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.page_header title="Settings" eyebrow="Your account" />

      <div class="settings-profile">
        <span class="settings-avatar">{initial(@current_scope.user)}</span>
        <div>
          <p class="settings-name">{@current_scope.user.name}</p>
          <p class="settings-meta">
            {@current_email} · {String.capitalize(@current_scope.user.role)}
          </p>
        </div>
      </div>

      <div class="settings-grid">
        <.settings_card
          id="settings-email"
          icon="hero-envelope"
          title="Email address"
          description="Used to sign in and for notifications. We send a link to the new address to confirm the change."
        >
          <.form
            for={@email_form}
            id="email_form"
            phx-submit="update_email"
            phx-change="validate_email"
            class="settings-form"
          >
            <.input
              field={@email_form[:email]}
              type="email"
              label="Email"
              autocomplete="username"
              spellcheck="false"
              required
            />
            <div class="settings-actions">
              <.button variant="primary" phx-disable-with="Sending…">Change email</.button>
            </div>
          </.form>
        </.settings_card>

        <.settings_card
          id="settings-password"
          icon="hero-lock-closed"
          title="Password"
          description="Use at least 12 characters. You will be signed out of other devices."
        >
          <.form
            for={@password_form}
            id="password_form"
            action={~p"/users/update-password"}
            method="post"
            phx-change="validate_password"
            phx-submit="update_password"
            phx-trigger-action={@trigger_submit}
            class="settings-form"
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
            <div class="settings-actions">
              <.button variant="primary" phx-disable-with="Saving…">Save password</.button>
            </div>
          </.form>
        </.settings_card>

        <.settings_card
          id="settings-notifications"
          icon="hero-bell"
          title="Notifications"
          description="Choose how you hear about reminders, deadlines and work assigned to you."
        >
          <.form
            for={@notification_form}
            id="notification-preferences-form"
            phx-submit="update_notifications"
            class="settings-form"
          >
            <.input
              field={@notification_form[:in_app]}
              type="checkbox"
              label="In-app notifications (the bell at the top right)"
            />
            <.input
              field={@notification_form[:email]}
              type="checkbox"
              label="Daily email digest"
            />
            <div class="settings-actions">
              <.button variant="primary">Save preferences</.button>
            </div>
          </.form>
        </.settings_card>

        <.settings_card
          id="beta-sigma-connection"
          icon="hero-sparkles"
          title="Beta Sigma"
          description="Connect your Beta Sigma account to clock in and send documents to Beta Sigma from here."
        >
          <%= if @beta_sigma_connected_at do %>
            <p id="beta-sigma-connected" class="settings-status settings-status-ok">
              <.icon name="hero-check-circle" class="size-5" />
              Connected since {Calendar.strftime(@beta_sigma_connected_at, "%d %b %Y")}
            </p>
            <div class="settings-actions">
              <button
                id="disconnect-beta-sigma"
                type="button"
                phx-click="disconnect_beta_sigma"
                data-confirm="Disconnect Beta Sigma? You can connect again with a token at any time."
                class="btn-secondary"
              >
                Disconnect
              </button>
              <button
                id="open-beta-sigma-connect"
                type="button"
                phx-click={show_modal("beta-sigma-connect-modal")}
                class="btn-secondary"
              >
                Change token
              </button>
            </div>
          <% else %>
            <p class="settings-status">
              <.icon name="hero-link-slash" class="size-5" /> Not connected
            </p>
            <div class="settings-actions">
              <button
                id="open-beta-sigma-connect"
                type="button"
                phx-click={show_modal("beta-sigma-connect-modal")}
                class="btn-primary"
              >
                <.icon name="hero-link" class="size-4" /> Connect Beta Sigma
              </button>
            </div>
          <% end %>
        </.settings_card>
      </div>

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
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :description, :string, required: true
  slot :inner_block, required: true

  defp settings_card(assigns) do
    ~H"""
    <section id={@id} class="settings-card">
      <header class="settings-card-head">
        <span class="settings-card-icon"><.icon name={@icon} class="size-5" /></span>
        <div>
          <h2 class="section-title">{@title}</h2>
          <p class="settings-card-copy">{@description}</p>
        </div>
      </header>
      <div class="settings-card-body">{render_slot(@inner_block)}</div>
    </section>
    """
  end

  defp initial(%{name: name, email: email}) do
    if(name in [nil, ""], do: email, else: name)
    |> String.first()
    |> String.upcase()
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
