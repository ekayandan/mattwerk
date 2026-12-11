defmodule StudioWeb.MyBookingsLive do
  use StudioWeb, :live_view

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Bookings
  alias Studio.Waitlist
  alias Studio.Utils
  alias Studio.Schedule.Class

  def mount(_params, _session, socket) do
    if connected?(socket), do: Studio.Schedule.sub()
    {:ok, socket |> assign(:page_title, "My bookings") |> ld()}
  end

  defp ld(socket) do
    u = socket.assigns.current_user
    n = Utils.now()

    l =
      Repo.all(
        from b in Booking,
          join: c in Class,
          on: c.id == b.class_id,
          where: b.user_id == ^u.id,
          order_by: [asc: c.starts_at, asc: b.id],
          select: {b, c}
      )

    up =
      Enum.filter(l, fn {b, c} ->
        b.cancelled != true && DateTime.compare(c.starts_at, n) == :gt
      end)

    old =
      l
      |> Enum.filter(fn {_b, c} -> DateTime.compare(c.starts_at, n) != :gt end)
      |> Enum.reverse()
      |> Enum.take(15)

    assign(socket, up: up, old: old, wl: Waitlist.for_user(u))
  end

  def handle_event("cancel", %{"id" => id}, socket) do
    case Bookings.cancel(socket.assigns.current_user, id) do
      {:ok, _b} ->
        {:noreply, ld(socket)}

      {:error, _} ->
        {:noreply, socket |> put_flash(:error, "That booking could not be cancelled.") |> ld()}
    end
  end

  def handle_event("leave_waitlist", %{"id" => class_id}, socket) do
    case Waitlist.leave(socket.assigns.current_user, class_id) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "You left the waiting list.") |> ld()}
      {:error, _} -> {:noreply, ld(socket)}
    end
  end

  def handle_event("nm", _, socket) do
    u = socket.assigns.current_user
    {:ok, u} = Repo.update(Ecto.Changeset.change(u, no_mail: u.no_mail != true))
    {:noreply, assign(socket, :current_user, u)}
  end

  # Bookings or waiting-list entries changed elsewhere (another tab, the owner,
  # a capacity edit): reload so the lists never show a stale state.
  def handle_info({:class_changed, _id}, socket), do: {:noreply, ld(socket)}
  def handle_info(_, socket), do: {:noreply, socket}

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} tab="b">
      <h1 class="text-2xl font-semibold tracking-tight text-neutral">My bookings</h1>
      <h2 class="text-[13px] font-semibold text-neutral">Upcoming</h2>
      <%= if @up == [] do %>
        <p class="rounded-box border border-dashed border-base-300 bg-base-100 px-4 py-8 text-center text-sm text-base-content/80">
          Nothing booked.
          <.link navigate={~p"/"} class="link link-primary font-semibold">See the schedule</.link>
        </p>
      <% else %>
        <ul
          class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100"
          id="up"
        >
          <%= for {b, c} <- @up do %>
            <li class="flex items-center gap-3 p-3" id={"b-#{b.id}"}>
              <span class="flex size-12 shrink-0 flex-col items-center justify-center rounded-lg bg-primary/10 text-primary">
                <span class="text-xs font-medium leading-none">{Calendar.strftime(
                  Utils.loc(c.starts_at),
                  "%a"
                )}</span>
                <span class="text-[17px] font-bold leading-tight">{Utils.loc(c.starts_at).day}</span>
              </span>
              <span class="min-w-0 flex-1">
                <.link
                  navigate={~p"/classes/#{c.id}"}
                  class="block truncate font-semibold text-neutral"
                >{c.title}</.link>
                <span class="block text-[13px] text-base-content/80">{Utils.f(c.starts_at, :t)} · {c.teacher}</span>
              </span>
              <button class="btn btn-outline btn-error h-11" phx-click="cancel" phx-value-id={b.id}>Cancel</button>
            </li>
          <% end %>
        </ul>
      <% end %>
      <%= if @wl != [] do %>
        <h2 class="pt-2 text-[13px] font-semibold text-neutral">Waiting list</h2>
        <ul
          class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100"
          id="wl"
        >
          <%= for {e, c} <- @wl do %>
            <li class="flex items-center gap-3 p-3" id={"w-#{e.id}"}>
              <span class="min-w-0 flex-1">
                <.link
                  navigate={~p"/classes/#{c.id}"}
                  class="block truncate font-semibold text-neutral"
                >{c.title}</.link>
                <span class="block text-[13px] text-base-content/80">{Utils.f(c.starts_at, :d)} · {Utils.f(
                  c.starts_at,
                  :t
                )} · On the waiting list</span>
              </span>
              <button class="btn btn-outline h-11" phx-click="leave_waitlist" phx-value-id={c.id}>Leave</button>
            </li>
          <% end %>
        </ul>
      <% end %>
      <%= if @old != [] do %>
        <h2 class="pt-2 text-[13px] font-semibold text-neutral">Past</h2>
        <ul
          class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100"
          id="old"
        >
          <%= for {b, c} <- @old do %>
            <li class="flex min-h-14 items-center gap-3 px-3 py-2">
              <span class="min-w-0 flex-1">
                <span class="block truncate font-medium text-neutral">{c.title}</span>
                <span class="block text-[13px] text-base-content/80">{Utils.f(c.starts_at, :d)} · {Utils.f(
                  c.starts_at,
                  :t
                )}</span>
              </span>
              <%= if b.cancelled do %>
                <span class="badge badge-soft badge-sm gap-1.5">
                  <span class="size-1.5 rounded-full bg-current"></span>Cancelled
                </span>
              <% else %>
                <%= if b.checked_in_at do %>
                  <span class="badge badge-soft badge-success badge-sm gap-1.5">
                    <span class="size-1.5 rounded-full bg-current"></span>Attended
                  </span>
                <% else %>
                  <span class="badge badge-soft badge-warning badge-sm gap-1.5">
                    <span class="size-1.5 rounded-full bg-current"></span>Missed
                  </span>
                <% end %>
              <% end %>
            </li>
          <% end %>
        </ul>
      <% end %>
      <h2 class="pt-2 text-[13px] font-semibold text-neutral">Emails</h2>
      <label
        class="flex min-h-14 items-center gap-3 rounded-box border border-base-300 bg-base-100 px-3 py-2"
        id="nm"
      >
        <span class="min-w-0 flex-1">
          <span class="block font-medium text-neutral">Reminder emails</span>
          <span class="block text-[13px] text-base-content/80">One email the day before each class</span>
        </span>
        <input
          type="checkbox"
          class="toggle toggle-primary"
          checked={@current_user.no_mail != true}
          phx-click="nm"
        />
      </label>
    </Layouts.app>
    """
  end
end
