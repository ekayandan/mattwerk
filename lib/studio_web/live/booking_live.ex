defmodule StudioWeb.BookingLive do
  use StudioWeb, :live_view

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Utils
  alias Studio.Schedule.Class

  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Studio.PubSub, "schedule")

    case Repo.get(Class, Utils.to_i(id)) do
      nil ->
        {:ok, socket |> put_flash(:error, "Something went wrong") |> push_navigate(to: "/")}

      c ->
        u = socket.assigns.current_user

        cnt =
          Repo.one(
            from b in Booking,
              where: b.class_id == ^c.id and b.cancelled == false,
              select: count(b.id)
          )

        mine =
          Repo.all(
            from b in Booking,
              where: b.class_id == ^c.id and b.user_id == ^u.id and b.cancelled == false,
              order_by: [desc: b.id]
          )
          |> List.first()

        {:ok,
         socket
         |> assign(:c, c)
         |> assign(:cnt, cnt)
         |> assign(:left, c.capacity - cnt)
         |> assign(:mine, mine)
         |> assign(:st, Utils.st(c))
         |> assign(:page_title, c.title)}
    end
  end

  def handle_event("book", _params, socket) do
    c = socket.assigns.c
    u = socket.assigns.current_user

    try do
      c2 = Repo.get!(Class, c.id)

      n =
        Repo.one(
          from b in Booking,
            where: b.class_id == ^c2.id and b.cancelled == false,
            select: count(b.id)
        )

      l =
        Repo.all(
          from b in Booking,
            join: k in Class,
            on: k.id == b.class_id,
            where: b.user_id == ^u.id and b.cancelled == true and not is_nil(b.cancelled_at),
            where:
              b.cancelled_at >
                ^DateTime.add(
                  Utils.now(),
                  -Application.get_env(:studio, :strike_days) * 86400,
                  :second
                ),
            order_by: [desc: b.cancelled_at],
            select: {b.cancelled_at, k.starts_at}
        )
        |> Enum.filter(fn {a, s} ->
          DateTime.diff(s, a) < Application.get_env(:studio, :late_hours) * 3600
        end)

      r =
        if length(l) >= Application.get_env(:studio, :strikes) and
             DateTime.diff(Utils.now(), elem(hd(l), 0)) <
               Application.get_env(:studio, :block_days) * 86400 do
          {:error,
           {:blocked,
            DateTime.add(
              elem(hd(l), 0),
              Application.get_env(:studio, :block_days) * 86400,
              :second
            )}}
        else
          if DateTime.compare(c2.starts_at, Utils.now()) == :gt do
            if DateTime.diff(c2.starts_at, Utils.now()) <= 14 * 86400 do
              if n < c2.capacity do
                {:ok, b} = Repo.insert(%Booking{user_id: u.id, class_id: c2.id, cancelled: false})

                if DateTime.diff(c2.starts_at, Utils.now()) > 86400 do
                  Studio.ReminderScheduler.add(b.id, c2.starts_at)
                end

                Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, c2.id})
                {:ok, b}
              else
                {:error, :full}
              end
            else
              {:error, {:not_open, DateTime.add(c2.starts_at, -14 * 86400, :second)}}
            end
          else
            {:error, :started}
          end
        end

      case r do
        {:error, reason} ->
          {:noreply, put_flash(socket, :error, reason_text(reason))}

        {:ok, b} ->
          {:noreply,
           socket
           |> assign(:c, c2)
           |> assign(:cnt, n + 1)
           |> assign(:left, c2.capacity - (n + 1))
           |> assign(:mine, b)
           |> assign(:st, Utils.st(c2))
           |> put_flash(:info, "You're in! Class booked.")
           |> push_event("booked", %{})}
      end
    rescue
      _ -> {:noreply, put_flash(socket, :error, "Something went wrong")}
    end
  end

  def handle_event("cancel", %{"id" => id}, socket) do
    b = Repo.get(Booking, Utils.to_i(id))

    if b do
      b |> Ecto.Changeset.change(%{cancelled: true, cancelled_at: Utils.now()}) |> Repo.update()
      Studio.ReminderScheduler.del(b.id)
      Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, b.class_id})
      c = socket.assigns.c
      u = socket.assigns.current_user

      cnt =
        Repo.one(
          from b in Booking,
            where: b.class_id == ^c.id and b.cancelled == false,
            select: count(b.id)
        )

      mine =
        Repo.all(
          from b in Booking,
            where: b.class_id == ^c.id and b.user_id == ^u.id and b.cancelled == false,
            order_by: [desc: b.id]
        )
        |> List.first()

      {:noreply,
       socket
       |> assign(:cnt, cnt)
       |> assign(:left, c.capacity - cnt)
       |> assign(:mine, mine)
       |> put_flash(:info, "Booking cancelled.")}
    else
      {:noreply, put_flash(socket, :error, "Something went wrong")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp reason_text(:full), do: "Sorry, this class is full."

  defp reason_text({:not_open, t}),
    do: "Booking for this class is not open yet. It opens on #{Utils.f(t, :d)}."

  defp reason_text(:started), do: "This class has already started."

  defp reason_text({:blocked, t}),
    do:
      "Booking is paused because of repeated late cancellations. You can book again on #{Utils.f(t, :d)}."

  def handle_info({:class_changed, id}, socket) do
    c = socket.assigns.c

    if id == c.id do
      cnt = Booking.n(c.id)

      {:noreply,
       socket |> assign(:cnt, cnt) |> assign(:left, c.capacity - cnt) |> assign(:st, Utils.st(c))}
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
                <button class="btn btn-primary h-12 w-full" phx-click="book" id="book">Book</button>
              <% else %>
                <button class="btn h-12 w-full" disabled id="book">Book</button>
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
