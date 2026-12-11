defmodule StudioWeb.Admin.AttendeesLive do
  use StudioWeb, :live_view

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Utils
  alias Studio.Waitlist
  alias Studio.Schedule.Class

  def mount(%{"id" => id}, _session, socket) do
    c = Repo.get!(Class, id)
    if connected?(socket), do: Phoenix.PubSub.subscribe(Studio.PubSub, "schedule")
    {:ok, socket |> assign(:c, c) |> assign(:page_title, c.title) |> ld()}
  end

  defp ld(socket) do
    c = socket.assigns.c

    l =
      Repo.all(
        from b in Booking, where: b.class_id == ^c.id, preload: [:user], order_by: [asc: b.id]
      )

    a = l |> Enum.filter(fn b -> b.cancelled != true end) |> Enum.sort_by(fn b -> b.user.name end)
    x = Enum.filter(l, fn b -> b.cancelled == true end)

    assign(socket,
      a: a,
      x: x,
      w: Waitlist.list(c.id),
      n: Enum.count(a, fn b -> b.checked_in_at != nil end),
      fw: Enum.count(a, & &1.from_waitlist)
    )
  end

  def handle_event("chk", %{"id" => id}, socket) do
    b = Repo.get!(Booking, id)
    v = if b.checked_in_at, do: nil, else: Utils.now()
    Repo.update!(Ecto.Changeset.change(b, checked_in_at: v))
    {:noreply, ld(socket)}
  end

  def handle_info({:class_changed, id}, socket) do
    if id == socket.assigns.c.id, do: {:noreply, ld(socket)}, else: {:noreply, socket}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} tab="c">
      <.link
        navigate={~p"/admin/classes"}
        class="inline-flex h-11 items-center gap-1.5 text-sm font-semibold text-primary"
      >
        <.icon name="hero-arrow-left" class="size-4" /> Classes
      </.link>
      <div>
        <h1 class="text-2xl font-semibold tracking-tight text-neutral">{@c.title}</h1>
        <p class="mt-0.5 text-sm text-base-content/80">
          {Utils.f(@c.starts_at, :dd)} · {Utils.f(@c.starts_at, :t)} · {@c.teacher}
        </p>
      </div>
      <div class="grid grid-cols-3 gap-2" id="sum">
        <div class="rounded-box border border-base-300 bg-base-100 p-3">
          <p class="text-xs font-medium text-base-content/80">Booked</p>
          <p class="text-xl font-semibold tabular-nums text-neutral" id="k">
            {length(@a)} of {@c.capacity}
          </p>
        </div>
        <div class="rounded-box border border-base-300 bg-base-100 p-3">
          <p class="text-xs font-medium text-base-content/80">Checked in</p>
          <p class="text-xl font-semibold tabular-nums text-neutral" id="n">{@n}</p>
        </div>
        <div class="rounded-box border border-base-300 bg-base-100 p-3">
          <p class="text-xs font-medium text-base-content/80">From waiting list</p>
          <p class="text-xl font-semibold tabular-nums text-neutral" id="fw">{@fw}</p>
        </div>
      </div>
      <ul
        class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100"
        id="a"
      >
        <%= if @a == [] do %>
          <li class="px-3 py-8 text-center text-sm text-base-content/80">Nobody booked.</li>
        <% end %>
        <%= for b <- @a do %>
          <li class="flex min-h-15 items-center gap-3 px-3 py-2" id={"b-#{b.id}"}>
            <span class="min-w-0 flex-1 truncate font-medium text-neutral">{b.user.name}</span>
            <%= if b.checked_in_at do %>
              <button
                class="btn btn-soft btn-success h-11 tabular-nums"
                phx-click="chk"
                phx-value-id={b.id}
              ><.icon
                name="hero-check"
                class="size-4"
              /> {Utils.f(b.checked_in_at, :t)}</button>
            <% else %>
              <button class="btn btn-outline h-11" phx-click="chk" phx-value-id={b.id}>Check in</button>
            <% end %>
          </li>
        <% end %>
      </ul>
      <h2 class="pt-2 text-[13px] font-semibold text-neutral">Waiting list</h2>
      <ul
        class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100"
        id="w"
      >
        <%= if @w == [] do %>
          <li class="px-3 py-4 text-center text-sm text-base-content/80">Nobody waiting.</li>
        <% end %>
        <%= for e <- @w do %>
          <li class="flex min-h-12 items-center gap-3 px-3 py-2" id={"w-#{e.id}"}>
            <span class="min-w-0 flex-1 truncate font-medium text-neutral">{e.user.name}</span>
            <span class="text-xs text-base-content/70">joined {Utils.f(e.inserted_at)}</span>
          </li>
        <% end %>
      </ul>
      <%= if @x != [] do %>
        <h2 class="pt-2 text-[13px] font-semibold text-base-content/80">Cancelled</h2>
        <ul class="text-sm text-base-content/70" id="x">
          <%= for b <- @x do %>
            <li class="px-3 py-1">
              <s>{b.user.name}</s> <span class="text-xs">{Utils.f(b.cancelled_at)}</span>
            </li>
          <% end %>
        </ul>
      <% end %>
    </Layouts.app>
    """
  end
end
