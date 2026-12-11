defmodule StudioWeb.BookingLive do
  use StudioWeb, :live_view

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Bookings
  alias Studio.Waitlist
  alias Studio.Utils
  alias Studio.Schedule.Class

  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Studio.PubSub, "schedule")

    case Repo.get(Class, Utils.to_i(id)) do
      nil ->
        {:ok, socket |> put_flash(:error, "Something went wrong") |> push_navigate(to: "/")}

      c ->
        u = socket.assigns.current_user

        cnt = Bookings.count(c.id)
        mine = Bookings.mine(u, c.id)

        {:ok,
         socket
         |> assign(:c, c)
         |> assign(:cnt, cnt)
         |> assign(:left, c.capacity - cnt)
         |> assign(:mine, mine)
         |> assign(:waiting, Waitlist.on_list?(u, c.id))
         |> assign(:st, Utils.st(c))
         |> assign(:page_title, c.title)}
    end
  end

  def handle_event("book", _params, socket) do
    c = socket.assigns.c
    u = socket.assigns.current_user

    case Bookings.book(u, c.id) do
      {:error, :full} ->
        cnt = Bookings.count(c.id)

        {:noreply,
         socket
         |> assign(:cnt, cnt)
         |> assign(:left, c.capacity - cnt)
         |> put_flash(:error, "Sorry, this class just filled up. You can join the waiting list.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, reason_text(reason))}

      {:ok, b} ->
        c2 = Repo.get!(Class, c.id)
        cnt = Bookings.count(c2.id)

        {:noreply,
         socket
         |> assign(:c, c2)
         |> assign(:cnt, cnt)
         |> assign(:left, c2.capacity - cnt)
         |> assign(:mine, b)
         |> assign(:waiting, false)
         |> assign(:st, Utils.st(c2))
         |> put_flash(:info, "You're in! Class booked.")
         |> push_event("booked", %{})}
    end
  end

  def handle_event("cancel", %{"id" => id}, socket) do
    c = socket.assigns.c
    u = socket.assigns.current_user

    case Bookings.cancel(u, id) do
      {:ok, _b} ->
        cnt = Bookings.count(c.id)

        {:noreply,
         socket
         |> assign(:cnt, cnt)
         |> assign(:left, c.capacity - cnt)
         |> assign(:mine, Bookings.mine(u, c.id))
         |> put_flash(:info, "Booking cancelled.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "That booking could not be cancelled.")}
    end
  end

  def handle_event("join_waitlist", _params, socket) do
    c = socket.assigns.c
    u = socket.assigns.current_user

    case Waitlist.join(u, c.id) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:waiting, true)
         |> put_flash(:info, "You're on the waiting list. We'll email you if a spot opens.")}

      {:error, :not_full} ->
        {:noreply, put_flash(socket, :error, "There is a free spot now, you can book it.")}

      {:error, :already_booked} ->
        {:noreply, put_flash(socket, :error, "You already booked this class.")}

      {:error, :already_on_list} ->
        {:noreply, assign(socket, :waiting, true)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, reason_text(reason))}
    end
  end

  def handle_event("leave_waitlist", _params, socket) do
    c = socket.assigns.c
    u = socket.assigns.current_user
    Waitlist.leave(u, c.id)

    {:noreply,
     socket |> assign(:waiting, false) |> put_flash(:info, "You left the waiting list.")}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp reason_text(:already_booked), do: "You already have a spot in this class."

  defp reason_text({:not_open, t}),
    do: "Booking for this class is not open yet. It opens on #{Utils.f(t, :d)}."

  defp reason_text(:started), do: "This class has already started."

  defp reason_text({:blocked, t}),
    do:
      "Booking is paused because of repeated late cancellations. You can book again on #{Utils.f(t, :d)}."

  defp reason_text(_), do: "Something went wrong"

  def handle_info({:class_changed, id}, socket) do
    c = socket.assigns.c

    if id == c.id do
      cnt = Booking.n(c.id)
      u = socket.assigns.current_user

      {:noreply,
       socket
       |> assign(:cnt, cnt)
       |> assign(:left, c.capacity - cnt)
       |> assign(:mine, Bookings.mine(u, c.id))
       |> assign(:waiting, Waitlist.on_list?(u, c.id))
       |> assign(:st, Utils.st(c))}
    else
      {:noreply, socket}
    end
  end

  def handle_info(_, socket), do: {:noreply, socket}

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} tab="s">
      <.link
        navigate={~p"/?d=#{Utils.f(@c.starts_at, :i)}"}
        class="inline-flex h-11 items-center gap-1.5 text-sm font-semibold text-primary"
      >
        <.icon name="hero-arrow-left" class="size-4" /> Schedule
      </.link>
      <div class="space-y-5 rounded-box border border-base-300 bg-base-100 p-5 shadow-xs">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight text-neutral">{@c.title}</h1>
          <p class="mt-1 text-sm text-base-content/80">with {@c.teacher}</p>
        </div>
        <dl class="space-y-3">
          <div class="flex items-center gap-3">
            <span class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-primary/10 text-primary">
              <.icon name="hero-calendar-days" class="size-5" />
            </span>
            <div>
              <dt class="text-xs font-medium text-base-content/80">Day</dt>
              <dd class="font-semibold text-neutral">{Utils.f(@c.starts_at, :dd)}</dd>
            </div>
          </div>
          <div class="flex items-center gap-3">
            <span class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-primary/10 text-primary">
              <.icon name="hero-clock" class="size-5" />
            </span>
            <div>
              <dt class="text-xs font-medium text-base-content/80">Time</dt>
              <dd class="font-semibold tabular-nums text-neutral">
                {Utils.f(@c.starts_at, :t)} – {Utils.f(Utils.e(@c), :t)}
                <span class="font-normal text-base-content/80">· {@c.duration} min</span>
              </dd>
            </div>
          </div>
        </dl>
        <%= if @st == 1 do %>
          <div class="space-y-2 rounded-lg bg-base-200 p-3">
            <div class="flex items-baseline justify-between gap-2">
              <p class="font-semibold text-neutral" id="left">
                <%= if @left > 0 do %>
                  {@left} of {@c.capacity} spots left
                <% else %>
                  Full
                <% end %>
              </p>
              <%= if @left > 0 and @left <= 3 do %>
                <span class="text-xs font-medium text-warning">Almost full</span>
              <% end %>
            </div>
            <div class="h-2 overflow-hidden rounded-full bg-base-300">
              <div
                class="h-2 rounded-full bg-primary"
                style={"width: #{min(100, div(@cnt * 100, max(@c.capacity, 1)))}%"}
              >
              </div>
            </div>
          </div>
          <div>
            <%= if @mine do %>
              <div
                class="space-y-3 rounded-lg border border-success/30 bg-success/10 p-4 text-center"
                id="booked"
              >
                <p class="flex items-center justify-center gap-2 text-lg font-semibold text-success">
                  <.icon name="hero-check-circle" class="size-6" /> Class booked
                </p>
                <p class="text-sm text-base-content/80">
                  {Utils.f(@c.starts_at, :dd)} at {Utils.f(@c.starts_at, :t)}
                </p>
                <button
                  class="btn btn-outline btn-error h-12 w-full"
                  phx-click="cancel"
                  phx-value-id={@mine.id}
                  id="cancel"
                >
                  Cancel booking
                </button>
              </div>
            <% else %>
              <%= if @left > 0 do %>
                <p
                  :if={@waiting}
                  class="mb-2 rounded-lg bg-info/10 p-3 text-center text-sm font-medium text-info"
                  id="spot-open"
                >
                  You're on the waiting list and a spot is open. Book it now!
                </p>
                <button class="btn btn-primary h-12 w-full" phx-click="book" id="book">Book</button>
              <% else %>
                <%= if @waiting do %>
                  <div
                    class="space-y-3 rounded-lg border border-info/30 bg-info/10 p-4 text-center"
                    id="waiting"
                  >
                    <p class="flex items-center justify-center gap-2 text-lg font-semibold text-info">
                      <.icon name="hero-clock" class="size-6" /> You're on the waiting list
                    </p>
                    <p class="text-sm text-base-content/80">
                      We'll email you if a spot opens. It goes to whoever books first.
                    </p>
                    <button
                      class="btn btn-outline h-12 w-full"
                      phx-click="leave_waitlist"
                      id="leave-waitlist"
                    >
                      Leave waiting list
                    </button>
                  </div>
                <% else %>
                  <button
                    class="btn btn-primary h-12 w-full"
                    phx-click="join_waitlist"
                    id="join-waitlist"
                  >
                    Join waiting list
                  </button>
                <% end %>
              <% end %>
            <% end %>
          </div>
        <% end %>
        <%= if @st == 2 do %>
          <p class="rounded-lg bg-base-200 p-3 text-sm text-base-content/80">
            Booking opens on {Utils.f(DateTime.add(@c.starts_at, -14 * 86400, :second), :d)}.
          </p>
        <% end %>
        <%= if @st == 0 do %>
          <p class="rounded-lg bg-base-200 p-3 text-sm text-base-content/80">
            This class has already started.
          </p>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
