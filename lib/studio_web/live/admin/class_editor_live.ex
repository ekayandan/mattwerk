defmodule StudioWeb.Admin.ClassEditorLive do
  use StudioWeb, :live_view

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Schedule
  alias Studio.Schedule.Class
  alias Studio.Utils

  @ts ["Lena", "Ines", "Malte", "Deniz"]

  def mount(_params, _session, socket) do
    w = Date.beginning_of_week(Schedule.td())
    a = Utils.mk(Date.to_iso8601(w), "00:00")
    b = Utils.mk(Date.to_iso8601(Date.add(w, 7)), "00:00")

    l =
      Repo.all(
        from c in Class,
          where: c.starts_at >= ^a and c.starts_at < ^b,
          order_by: [asc: c.starts_at]
      )

    rows =
      Enum.map(l, fn c ->
        {c,
         Repo.one(
           from x in Booking,
             where: x.class_id == ^c.id and x.cancelled == false,
             select: count(x.id)
         )}
      end)

    {:ok,
     socket
     |> assign(:w, w)
     |> assign(:rows, rows)
     |> assign(:m, "n")
     |> assign(:id, nil)
     |> assign(:e, [])
     |> assign(:f, %{
       "title" => "",
       "teacher" => "Lena",
       "date" => Date.to_iso8601(w),
       "time" => "18:00",
       "duration" => "75",
       "capacity" => "14",
       "rep" => "1"
     })
     |> assign(:ts, @ts)
     |> assign(:page_title, "Classes")}
  end

  def handle_event("wk", %{"x" => x}, socket) do
    w = socket.assigns.w

    w =
      if x == "p" do
        Date.add(w, -7)
      else
        if x == "n" do
          Date.add(w, 7)
        else
          Date.beginning_of_week(Schedule.td())
        end
      end

    a = Utils.mk(Date.to_iso8601(w), "00:00")
    b = Utils.mk(Date.to_iso8601(Date.add(w, 7)), "00:00")

    l =
      Repo.all(
        from c in Class,
          where: c.starts_at >= ^a and c.starts_at < ^b,
          order_by: [asc: c.starts_at]
      )

    rows =
      Enum.map(l, fn c ->
        {c,
         Repo.one(
           from x in Booking,
             where: x.class_id == ^c.id and x.cancelled == false,
             select: count(x.id)
         )}
      end)

    f =
      if socket.assigns.m == "n",
        do: Map.put(socket.assigns.f, "date", Date.to_iso8601(w)),
        else: socket.assigns.f

    {:noreply, socket |> assign(:w, w) |> assign(:rows, rows) |> assign(:f, f)}
  end

  def handle_event("chg", %{"f" => f}, socket) do
    {:noreply, assign(socket, :f, Map.merge(socket.assigns.f, f))}
  end

  def handle_event("new", _params, socket) do
    {:noreply,
     socket
     |> assign(:m, "n")
     |> assign(:id, nil)
     |> assign(:e, [])
     |> assign(:f, %{
       "title" => "",
       "teacher" => "Lena",
       "date" => Date.to_iso8601(socket.assigns.w),
       "time" => "18:00",
       "duration" => "75",
       "capacity" => "14",
       "rep" => "1"
     })}
  end

  def handle_event("edit", %{"id" => id}, socket) do
    c = Repo.get(Class, id)

    if c do
      {:noreply,
       socket
       |> assign(:m, "e")
       |> assign(:id, c.id)
       |> assign(:e, [])
       |> assign(:f, %{
         "title" => c.title,
         "teacher" => c.teacher,
         "date" => Utils.f(c.starts_at, :i),
         "time" => Utils.f(c.starts_at, :t),
         "duration" => to_string(c.duration),
         "capacity" => to_string(c.capacity),
         "rep" => "1"
       })}
    else
      {:noreply, put_flash(socket, :error, "Something went wrong")}
    end
  end

  def handle_event("del", %{"id" => id}, socket) do
    c = Repo.get(Class, id)

    socket =
      if c do
        case Schedule.del(c) do
          {:ok, _} ->
            Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, c.id})
            put_flash(socket, :info, "Deleted")

          _ ->
            put_flash(socket, :error, "Something went wrong")
        end
      else
        put_flash(socket, :error, "Something went wrong")
      end

    w = socket.assigns.w
    a = Utils.mk(Date.to_iso8601(w), "00:00")
    b = Utils.mk(Date.to_iso8601(Date.add(w, 7)), "00:00")

    l =
      Repo.all(
        from c in Class,
          where: c.starts_at >= ^a and c.starts_at < ^b,
          order_by: [asc: c.starts_at]
      )

    rows =
      Enum.map(l, fn c ->
        {c,
         Repo.one(
           from x in Booking,
             where: x.class_id == ^c.id and x.cancelled == false,
             select: count(x.id)
         )}
      end)

    socket =
      if socket.assigns.id == Utils.to_i(id),
        do: socket |> assign(:m, "n") |> assign(:id, nil),
        else: socket

    {:noreply, assign(socket, :rows, rows)}
  end

  def handle_event("save", %{"f" => f}, socket) do
    f = Map.merge(socket.assigns.f, f)
    e = []
    e = if Utils.blank?(f["title"]), do: e ++ ["Title is missing"], else: e
    e = if Utils.blank?(f["teacher"]), do: e ++ ["Teacher is missing"], else: e

    e =
      case Date.from_iso8601(f["date"] || "") do
        {:ok, _} -> e
        _ -> e ++ ["Date is not valid"]
      end

    e = if Regex.match?(~r/^\d\d:\d\d$/, f["time"] || ""), do: e, else: e ++ ["Time is not valid"]
    e = if Utils.to_i(f["duration"]) < 1, do: e ++ ["Duration must be at least 1"], else: e
    e = if Utils.to_i(f["capacity"]) < 1, do: e ++ ["Capacity must be at least 1"], else: e

    if e != [] do
      {:noreply, socket |> assign(:e, e) |> assign(:f, f)}
    else
      try do
        t0 = Utils.mk(f["date"], f["time"])

        socket =
          if socket.assigns.m == "e" do
            old = Repo.get!(Class, socket.assigns.id)

            {:ok, c} =
              Schedule.upd(old, %{
                title: String.trim(f["title"]),
                teacher: f["teacher"],
                starts_at: t0,
                duration: Utils.to_i(f["duration"]),
                capacity: Utils.to_i(f["capacity"])
              })

            Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, c.id})

            # More mats can free spots for the waiting list, like a cancellation does.
            if c.capacity > old.capacity, do: Studio.Waitlist.spot_opened_async(c.id)

            put_flash(socket, :info, "Saved")
          else
            n = Utils.to_i(f["rep"])
            n = if n < 1, do: 1, else: n
            n = if n > 52, do: 52, else: n

            for i <- 0..(n - 1) do
              c =
                Repo.insert!(%Class{
                  title: String.trim(f["title"]),
                  teacher: f["teacher"],
                  starts_at: DateTime.add(t0, i * 7 * 86400, :second),
                  duration: Utils.to_i(f["duration"]),
                  capacity: Utils.to_i(f["capacity"])
                })

              Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, c.id})
            end

            put_flash(socket, :info, if(n > 1, do: "#{n} classes created", else: "Class created"))
          end

        w = socket.assigns.w
        a = Utils.mk(Date.to_iso8601(w), "00:00")
        b = Utils.mk(Date.to_iso8601(Date.add(w, 7)), "00:00")

        l =
          Repo.all(
            from c in Class,
              where: c.starts_at >= ^a and c.starts_at < ^b,
              order_by: [asc: c.starts_at]
          )

        rows =
          Enum.map(l, fn c ->
            {c,
             Repo.one(
               from x in Booking,
                 where: x.class_id == ^c.id and x.cancelled == false,
                 select: count(x.id)
             )}
          end)

        {:noreply,
         socket
         |> assign(:rows, rows)
         |> assign(:m, "n")
         |> assign(:id, nil)
         |> assign(:e, [])
         |> assign(:f, %{
           "title" => "",
           "teacher" => "Lena",
           "date" => Date.to_iso8601(w),
           "time" => "18:00",
           "duration" => "75",
           "capacity" => "14",
           "rep" => "1"
         })}
      rescue
        _ -> {:noreply, socket |> put_flash(:error, "Something went wrong") |> assign(:f, f)}
      end
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} tab="c" wide>
      <div class="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
        <h1 class="text-2xl font-semibold tracking-tight text-neutral">Classes</h1>
        <div class="flex items-center gap-1">
          <%= if @w != Date.beginning_of_week(Schedule.td()) do %>
            <a
              href="#"
              phx-click="wk"
              phx-value-x="t"
              class="link link-primary mr-2 text-sm font-semibold"
            >today</a>
          <% end %>
          <button
            class="btn btn-square h-11 w-11 border-base-300 bg-base-100"
            phx-click="wk"
            phx-value-x="p"
            aria-label="Previous week"
          ><.icon name="hero-chevron-left" class="size-4" /></button>
          <span class="min-w-44 text-center font-semibold text-neutral">
            {Calendar.strftime(@w, "%-d %b")} – {Calendar.strftime(Date.add(@w, 6), "%-d %b %Y")}
          </span>
          <button
            class="btn btn-square h-11 w-11 border-base-300 bg-base-100"
            phx-click="wk"
            phx-value-x="n"
            aria-label="Next week"
          ><.icon name="hero-chevron-right" class="size-4" /></button>
        </div>
      </div>

      <div class="flex flex-wrap items-start gap-6">
        <div class="min-w-0 flex-[999_1_32rem] overflow-x-auto rounded-box border border-base-300 bg-base-100">
          <table class="table" id="rows">
            <thead>
              <tr>
                <th>When</th><th>Class</th><th>Booked</th><th class="text-right">Actions</th>
              </tr>
            </thead>
            <tbody>
              <%= if @rows == [] do %>
                <tr>
                  <td colspan="4" class="py-8 text-center text-base-content/80">
                    No classes this week.
                  </td>
                </tr>
              <% end %>
              <%= for {c, n} <- @rows do %>
                <tr id={"r-#{c.id}"} class={if @id == c.id, do: "bg-primary/10", else: ""}>
                  <td class="whitespace-nowrap">
                    <span class="block text-base-content/80">{Utils.f(c.starts_at, :d)}</span><span class="font-semibold tabular-nums text-neutral">{Utils.f(
                      c.starts_at,
                      :t
                    )}</span>
                  </td>
                  <td class="whitespace-nowrap">
                    <span class="block font-semibold text-neutral">{c.title}</span><span class="text-[13px] text-base-content/80">{c.teacher} · {c.duration} min</span>
                  </td>
                  <td class={
                    if n > c.capacity,
                      do: "font-semibold tabular-nums text-error",
                      else: "tabular-nums"
                  }>
                    {n} / {c.capacity}
                  </td>
                  <td class="whitespace-nowrap text-right">
                    <.link
                      navigate={~p"/admin/classes/#{c.id}"}
                      class="link link-primary font-semibold no-underline"
                    >Attendees</.link>
                    <a
                      href="#"
                      phx-click="edit"
                      phx-value-id={c.id}
                      class="link link-primary ml-4 font-semibold no-underline"
                    >Edit</a>
                    <a
                      href="#"
                      phx-click="del"
                      phx-value-id={c.id}
                      data-confirm={"Delete " <> c.title <> " on " <> Utils.f(c.starts_at, :d) <> "?"}
                      class="link ml-4 font-semibold text-error no-underline"
                    >Delete</a>
                  </td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>

        <div class="min-w-0 flex-[1_1_20rem] rounded-box border border-base-300 bg-base-100 p-5">
          <div class="flex items-center justify-between">
            <h2 class="text-lg font-semibold text-neutral">
              {if @m == "e", do: "Edit class", else: "New class"}
            </h2>
            <%= if @m == "e" do %>
              <a href="#" phx-click="new" class="link link-primary text-sm font-semibold no-underline">Cancel</a>
            <% end %>
          </div>
          <%= if @e != [] do %>
            <ul
              class="mt-3 list-disc rounded-lg bg-error/10 py-2 pl-8 pr-3 text-sm text-error"
              id="errs"
            >
              <%= for x <- @e do %>
                <li>{x}</li>
              <% end %>
            </ul>
          <% end %>
          <form phx-change="chg" phx-submit="save" id="f" class="mt-4 grid grid-cols-2 gap-3">
            <label class="col-span-2 text-sm font-semibold text-neutral">
              Title
              <input
                type="text"
                name="f[title]"
                value={@f["title"]}
                class="input mt-1.5 h-11 w-full font-normal"
              />
            </label>
            <label class="text-sm font-semibold text-neutral">
              Teacher
              <select name="f[teacher]" class="select mt-1.5 h-11 w-full font-normal">
                <%= for t <- (if @f["teacher"] in @ts, do: @ts, else: @ts ++ [@f["teacher"]]) do %>
                  <option value={t} selected={t == @f["teacher"]}>{t}</option>
                <% end %>
              </select>
            </label>
            <label class="text-sm font-semibold text-neutral">
              Capacity
              <input
                type="number"
                name="f[capacity]"
                value={@f["capacity"]}
                class="input mt-1.5 h-11 w-full font-normal"
              />
            </label>
            <label class="text-sm font-semibold text-neutral">
              Date
              <input
                type="date"
                name="f[date]"
                value={@f["date"]}
                class="input mt-1.5 h-11 w-full font-normal"
              />
            </label>
            <label class="text-sm font-semibold text-neutral">
              Time
              <input
                type="time"
                name="f[time]"
                value={@f["time"]}
                class="input mt-1.5 h-11 w-full font-normal"
              />
            </label>
            <label class="text-sm font-semibold text-neutral">
              Minutes
              <input
                type="number"
                name="f[duration]"
                value={@f["duration"]}
                class="input mt-1.5 h-11 w-full font-normal"
              />
            </label>
            <%= if @m == "n" do %>
              <label class="text-sm font-semibold text-neutral">
                Repeat weekly, weeks
                <input
                  type="number"
                  name="f[rep]"
                  value={@f["rep"]}
                  min="1"
                  max="52"
                  class="input mt-1.5 h-11 w-full font-normal"
                />
              </label>
            <% else %>
              <span></span>
            <% end %>
            <button class="btn btn-primary col-span-2 h-11">{if @m == "e", do: "Save", else: "Create"}</button>
          </form>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
