defmodule Studio.Schedule do
  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Schedule.Class
  alias Studio.Utils

  def td, do: DateTime.to_date(DateTime.shift_zone!(DateTime.utc_now(), Utils.tz()))

  def conv(d, t) do
    case DateTime.new(d, t, Utils.tz()) do
      {:ok, x} -> DateTime.shift_zone!(x, "Etc/UTC")
      {:ambiguous, x, _} -> DateTime.shift_zone!(x, "Etc/UTC")
      {:gap, _, x} -> DateTime.shift_zone!(x, "Etc/UTC")
    end
  end

  def ws(d), do: Date.add(d, -(Date.day_of_week(d) - 1))

  def wk(d, o \\ nil) do
    d0 = Date.add(d, -(Date.day_of_week(d) - 1))
    {:ok, n0} = NaiveDateTime.new(d0, ~T[00:00:00])
    {:ok, n1} = NaiveDateTime.new(Date.add(d0, 7), ~T[00:00:00])

    t0 =
      case DateTime.from_naive(n0, Utils.tz()) do
        {:ok, x} -> DateTime.shift_zone!(x, "Etc/UTC")
        {:ambiguous, x, _} -> DateTime.shift_zone!(x, "Etc/UTC")
        {:gap, _, x} -> DateTime.shift_zone!(x, "Etc/UTC")
      end

    t1 =
      case DateTime.from_naive(n1, Utils.tz()) do
        {:ok, x} -> DateTime.shift_zone!(x, "Etc/UTC")
        {:ambiguous, x, _} -> DateTime.shift_zone!(x, "Etc/UTC")
        {:gap, _, x} -> DateTime.shift_zone!(x, "Etc/UTC")
      end

    q =
      from c in Class,
        left_join: b in Booking,
        on: b.class_id == c.id and b.cancelled == false,
        where: c.starts_at >= ^t0 and c.starts_at < ^t1,
        group_by: c.id,
        order_by: [asc: c.starts_at, asc: c.id],
        select: {c, count(b.id)}

    r = Enum.map(Repo.all(q), fn {c, n} -> %{c | booked: n} end)

    if o == :g do
      grp(r)
    else
      r
    end
  end

  def grp(l) do
    l
    |> Enum.reduce([], fn c, acc ->
      k = DateTime.to_date(Utils.loc(c.starts_at))

      case acc do
        [{^k, cs} | r] -> [{k, cs ++ [c]} | r]
        _ -> [{k, [c]} | acc]
      end
    end)
    |> Enum.reverse()
  end

  def left(c) do
    n = c.capacity - c.booked

    if n < 0 do
      0
    else
      n
    end
  end

  def full(c), do: left(c) == 0

  def chk(c, t) do
    if DateTime.compare(c.starts_at, t) == :gt do
      false
    else
      true
    end
  end

  def get(id) do
    try do
      Repo.get(Class, Utils.to_i(id))
    rescue
      _ -> nil
    end
  end

  def ins(a) do
    cs = Class.changeset(%Class{}, a)

    if cs.valid? do
      Repo.insert(cs)
    else
      {:error, cs}
    end
  end

  def upd(c, a) do
    cs = Class.changeset(c, a)

    if cs.valid? do
      Repo.update(cs)
    else
      {:error, cs}
    end
  end

  def del(c), do: Repo.delete(c)

  def sub, do: Phoenix.PubSub.subscribe(Studio.PubSub, "schedule")

  def pub(id), do: Phoenix.PubSub.broadcast(Studio.PubSub, "schedule", {:class_changed, id})
end
