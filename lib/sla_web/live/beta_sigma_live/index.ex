defmodule SlaWeb.BetaSigmaLive.Index do
  @moduledoc """
  The signed-in person's Beta Sigma workspace inside SLA: clock in and out, and
  see the knowledge buckets they can add documents to. Everything is fetched
  as that person through `Sla.BetaSigma`, using the token they connected in
  their settings.
  """
  use SlaWeb, :live_view

  alias Sla.BetaSigma

  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        page_title: "Beta Sigma",
        account: :loading,
        employments: :loading,
        buckets: :loading,
        linked?: BetaSigma.connected?(socket.assigns.current_scope.user)
      )

    if connected?(socket) and socket.assigns.linked?, do: send(self(), :load)
    {:ok, socket}
  end

  def handle_info(:load, socket) do
    user = socket.assigns.current_scope.user

    {:noreply,
     assign(socket,
       account: wrap(BetaSigma.me(user)),
       employments: wrap(BetaSigma.clock_status(user)),
       buckets: wrap(BetaSigma.list_buckets(user))
     )}
  end

  def handle_event("clock", %{"kind" => kind, "employment" => employment_id}, socket)
      when kind in ~w(clock_in clock_out break_start break_end) do
    user = socket.assigns.current_scope.user

    case BetaSigma.clock(user, kind, employment_id) do
      {:ok, _employment} ->
        {:noreply,
         socket
         |> assign(:employments, wrap(BetaSigma.clock_status(user)))
         |> put_flash(:info, "#{action_label(kind)} recorded.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, BetaSigma.describe_error(reason))}
    end
  end

  def handle_event("refresh", _params, socket) do
    send(self(), :load)
    {:noreply, socket}
  end

  defp wrap({:ok, value}), do: {:ok, value}
  defp wrap({:error, reason}), do: {:error, BetaSigma.describe_error(reason)}

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.page_header title="Beta Sigma" eyebrow="Group workspace">
        <:actions>
          <button
            :if={@linked?}
            id="beta-sigma-refresh"
            type="button"
            phx-click="refresh"
            class="btn-secondary"
          >
            <.icon name="hero-arrow-path" class="size-4" /> Refresh
          </button>
        </:actions>
      </.page_header>

      <section :if={!@linked?} id="beta-sigma-not-connected" class="content-card max-w-xl">
        <h2 class="text-lg font-bold">Connect your Beta Sigma account</h2>
        <p class="mt-1 text-sm text-slate-600">
          Create a token in Beta Sigma under Account settings → Connected apps, then paste it into
          your settings here. You only need to do this once.
        </p>
        <.link id="go-connect-beta-sigma" navigate={~p"/users/settings"} class="btn-primary mt-4">
          <.icon name="hero-link" class="size-4" /> Connect Beta Sigma
        </.link>
      </section>

      <p :if={@linked?} id="beta-sigma-account" class="mb-6 text-sm text-slate-600">
        <%= case @account do %>
          <% {:ok, account} -> %>
            Connected as <strong>{account["name"] || account["email"]}</strong> ({account["email"]}).
          <% {:error, message} -> %>
            <span class="text-rose-700">{message}</span>
          <% :loading -> %>
            Connecting to Beta Sigma…
        <% end %>
      </p>

      <div :if={@linked?} class="grid gap-6 lg:grid-cols-2">
        <section id="beta-sigma-clock" class="content-card">
          <h2 class="text-lg font-bold">Clock in and out</h2>
          <p class="mt-1 text-sm text-slate-500">
            Counts towards your Beta Sigma timesheet, exactly as if you clocked there.
          </p>

          <%= case @employments do %>
            <% {:ok, []} -> %>
              <p class="mt-4 text-sm text-slate-600">
                {BetaSigma.describe_error("no_employment")}
              </p>
            <% {:ok, employments} -> %>
              <div
                :for={employment <- employments}
                id={"employment-#{employment["id"]}"}
                class="mt-4 rounded-xl border border-slate-200 p-4 transition hover:border-amber-300"
              >
                <div class="flex items-center justify-between">
                  <div>
                    <p class="font-semibold">{employment["label"]}</p>
                    <p class="text-xs text-slate-500">
                      Worked today: {format_minutes(employment["worked_minutes"])}
                    </p>
                  </div>
                  <span class={[
                    "rounded-full px-2.5 py-1 text-xs font-bold",
                    status_class(employment["status"])
                  ]}>
                    {status_label(employment["status"])}
                  </span>
                </div>
                <div class="mt-4 flex flex-wrap gap-2">
                  <button
                    :for={kind <- actions_for(employment["status"])}
                    id={"#{kind}-#{employment["id"]}"}
                    type="button"
                    phx-click="clock"
                    phx-value-kind={kind}
                    phx-value-employment={employment["id"]}
                    phx-disable-with="Saving…"
                    class={
                      if kind in ~w(clock_in clock_out), do: "btn-primary", else: "btn-secondary"
                    }
                  >
                    {action_label(kind)}
                  </button>
                </div>
              </div>
            <% {:error, message} -> %>
              <p class="mt-4 text-sm text-rose-700">{message}</p>
            <% :loading -> %>
              <p class="mt-4 text-sm text-slate-500">Loading…</p>
          <% end %>
        </section>

        <section id="beta-sigma-buckets" class="content-card">
          <h2 class="text-lg font-bold">Knowledge buckets</h2>
          <p class="mt-1 text-sm text-slate-500">
            To add a document, open it under Document management and press Send to Beta Sigma.
          </p>

          <%= case @buckets do %>
            <% {:ok, []} -> %>
              <p class="mt-4 text-sm text-slate-600">You have no Beta Sigma buckets yet.</p>
            <% {:ok, buckets} -> %>
              <ul class="mt-4 divide-y divide-slate-100">
                <li :for={bucket <- buckets} id={"bucket-#{bucket["id"]}"} class="py-3">
                  <p class="font-semibold">{bucket["name"]}</p>
                  <p class="text-xs text-slate-500">
                    {bucket["company"]["name"]}
                    <span :if={"upload" in bucket["capabilities"]}> · you can add files</span>
                  </p>
                </li>
              </ul>
            <% {:error, message} -> %>
              <p class="mt-4 text-sm text-rose-700">{message}</p>
            <% :loading -> %>
              <p class="mt-4 text-sm text-slate-500">Loading…</p>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp actions_for("clocked_in"), do: ~w(break_start clock_out)
  defp actions_for("on_break"), do: ~w(break_end clock_out)
  defp actions_for(_out), do: ~w(clock_in)

  defp action_label("clock_in"), do: "Clock in"
  defp action_label("clock_out"), do: "Clock out"
  defp action_label("break_start"), do: "Start break"
  defp action_label("break_end"), do: "End break"

  defp status_label("clocked_in"), do: "Clocked in"
  defp status_label("on_break"), do: "On break"
  defp status_label(_), do: "Clocked out"

  defp status_class("clocked_in"), do: "bg-emerald-100 text-emerald-800"
  defp status_class("on_break"), do: "bg-amber-100 text-amber-800"
  defp status_class(_), do: "bg-slate-100 text-slate-600"

  defp format_minutes(minutes) when is_integer(minutes),
    do: "#{div(minutes, 60)}h #{rem(minutes, 60)}m"

  defp format_minutes(_), do: "0h 0m"
end
