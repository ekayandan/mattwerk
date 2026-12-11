defmodule StudioWeb.ScheduleLive do
  use StudioWeb, :live_view

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Schedule
  alias Studio.Utils

  def mount(_params, _session, socket) do
    if connected?(socket), do: Schedule.sub()
    {:ok, socket}
  end

  def handle_params(params, _uri, socket) do
    d =
      case Date.from_iso8601(params["d"] || "") do
        {:ok, d} -> d
        _ -> Schedule.td()
      end

    {:noreply, load(socket, d)}
  end

  def handle_info({:class_changed, _id}, socket), do: {:noreply, load(socket, socket.assigns.w)}
  def handle_info(_, socket), do: {:noreply, socket}

  defp load(socket, d) do
    w = Schedule.ws(d)
    t = Schedule.td()
    l = Schedule.wk(w, :g)

    {a, b} =
      if w == Schedule.ws(t) do
        Enum.split_with(l, fn {x, _} -> Date.compare(x, t) != :lt end)
      else
        {l, []}
      end

    ds =
      for i <- 0..6 do
        x = Date.add(w, i)

        k =
          cond do
            Enum.any?(a, fn {y, _} -> y == x end) -> 1
            Enum.any?(b, fn {y, _} -> y == x end) -> 2
            true -> 0
          end

        {x, k}
      end

    ids = for {_, cs} <- l, c <- cs, do: c.id
    u = socket.assigns.current_user

    mine =
      Repo.all(
        from b in Booking,
          where: b.user_id == ^u.id and b.cancelled == false and b.class_id in ^ids,
          select: b.class_id
      )
      |> MapSet.new()

    socket
    |> assign(:mine, mine)
    |> assign(:w, w)
    |> assign(:cur, Schedule.ws(t))
    |> assign(:t, t)
    |> assign(:days, a)
    |> assign(:old, b |> Enum.flat_map(fn {_, cs} -> cs end) |> Enum.reverse())
    |> assign(:ds, ds)
    |> assign(:page_title, "Schedule")
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} tab="s">
      <div class="flex items-center justify-between">
        <.link
          patch={~p"/?d=#{Date.to_iso8601(Date.add(@w, -7))}"}
          class="btn btn-ghost btn-square h-11 w-11"
          id="wk-prev"
          aria-label="Previous week"
        >
          <.icon name="hero-chevron-left" class="size-5" />
        </.link>
        <div class="text-center">
          <h1 class="font-semibold text-neutral">
            {Calendar.strftime(@w, "%-d %b")} – {Calendar.strftime(Date.add(@w, 6), "%-d %b %Y")}
          </h1>
          <%= if @w == @cur do %>
            <span class="text-xs font-medium text-base-content/80">This week</span>
          <% else %>
            <.link patch={~p"/"} class="link link-primary text-xs font-semibold">
              Back to this week
            </.link>
          <% end %>
        </div>
        <.link
          patch={~p"/?d=#{Date.to_iso8601(Date.add(@w, 7))}"}
          class="btn btn-ghost btn-square h-11 w-11"
          id="wk-next"
          aria-label="Next week"
        >
          <.icon name="hero-chevron-right" class="size-5" />
        </.link>
      </div>

      <nav class="grid grid-cols-7 gap-1" aria-label="Days of the week" id="ds">
        <%= for {x, k} <- @ds do %>
          <%= if k == 0 do %>
            <span class="flex h-13 flex-col items-center justify-center rounded-lg text-base-content/40">
              <span class="text-xs font-medium">{Calendar.strftime(x, "%a")}</span>
              <span class="text-[15px] font-semibold">{x.day}</span>
            </span>
          <% else %>
            <a
              href={if k == 2, do: "#old", else: "#d-" <> Date.to_iso8601(x)}
              class={[
                "flex h-13 flex-col items-center justify-center rounded-lg",
                x == @t && "bg-primary text-primary-content",
                x != @t && k == 1 && "border border-base-300 bg-base-100 text-neutral",
                x != @t && k == 2 && "text-base-content/70"
              ]}
            >
              <span class="text-xs font-medium">{Calendar.strftime(x, "%a")}</span>
              <span class="text-[15px] font-semibold">{x.day}</span>
            </a>
          <% end %>
        <% end %>
      </nav>

      <p :if={@days == [] and @old == []} class="py-10 text-center text-base-content/80">
        No classes this week.
      </p>

      <section
        :for={{day, cs} <- @days}
        class="scroll-mt-20 space-y-2"
        id={"d-" <> Date.to_iso8601(day)}
      >
        <h2 class="flex items-center gap-2 text-[13px] font-semibold text-neutral">
          <span
            :if={day == @t}
            class="rounded-field bg-primary/10 px-1.5 text-xs font-semibold text-primary"
          >
            Today
          </span>
          {Calendar.strftime(day, "%A, %-d %B")}
        </h2>
        <ul class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100">
          <li :for={c <- cs} id={"c-#{c.id}"}>
            <.link
              navigate={~p"/classes/#{c.id}"}
              class={[
                "flex min-h-16 items-center gap-3 px-3 py-2.5",
                Utils.st(c) == 0 && "opacity-50"
              ]}
            >
              <span class="w-12 shrink-0 text-[15px] font-semibold tabular-nums text-neutral">{Utils.f(
                c.starts_at,
                :t
              )}</span>
              <span class="min-w-0 flex-1">
                <span class="block truncate font-semibold text-neutral">{c.title}</span>
                <span class="block text-[13px] text-base-content/80">{c.teacher} · {c.duration} min</span>
              </span>
              <%= if Utils.st(c) == 1 do %>
                <%= if MapSet.member?(@mine, c.id) do %>
                  <span class="badge badge-success badge-sm gap-1">
                    <.icon name="hero-check" class="size-3" /> Booked
                  </span>
                <% else %>
                  <%= if Schedule.full(c) do %>
                    <span class="badge badge-neutral badge-sm">Full</span>
                  <% else %>
                    <span class={[
                      "badge badge-soft badge-sm gap-1.5",
                      if(Schedule.left(c) <= 3, do: "badge-warning", else: "badge-success")
                    ]}>
                      <span class="size-1.5 rounded-full bg-current"></span>{Utils.pl(
                        Schedule.left(c),
                        "spot"
                      )} left
                    </span>
                  <% end %>
                <% end %>
              <% end %>
              <%= if Utils.st(c) == 2 do %>
                <span class="text-xs text-base-content/80">from {Utils.f(
                  DateTime.add(c.starts_at, -14 * 86400, :second),
                  :d
                )}</span>
              <% end %>
            </.link>
          </li>
        </ul>
      </section>

      <section :if={@old != []} class="scroll-mt-20 space-y-2" id="old">
        <h2 class="text-[13px] font-semibold text-base-content/80">Earlier this week</h2>
        <ul class="divide-y divide-base-200 overflow-hidden rounded-box border border-base-300 bg-base-100">
          <li :for={c <- @old} id={"c-#{c.id}"}>
            <.link
              navigate={~p"/classes/#{c.id}"}
              class="flex min-h-16 items-center gap-3 px-3 py-2.5 opacity-60"
            >
              <span class="w-12 shrink-0 text-[15px] font-semibold tabular-nums">{Utils.f(
                c.starts_at,
                :t
              )}</span>
              <span class="min-w-0 flex-1">
                <span class="block truncate font-semibold">{c.title}</span>
                <span class="block text-[13px]">{Utils.f(c.starts_at, :d)} · {c.teacher}</span>
              </span>
            </.link>
          </li>
        </ul>
      </section>
    </Layouts.app>
    """
  end
end
