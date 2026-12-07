defmodule Studio.Utils do
  def now, do: DateTime.truncate(DateTime.utc_now(), :second)

  def tz, do: Application.get_env(:studio, :tz) || "Europe/Berlin"

  def loc(nil), do: nil
  def loc(%NaiveDateTime{} = n), do: loc(DateTime.from_naive!(n, "Etc/UTC"))
  def loc(dt), do: DateTime.shift_zone!(dt, tz())

  def f(dt, k \\ nil)
  def f(nil, _), do: ""
  def f(dt, :t), do: Calendar.strftime(loc(dt), "%H:%M")
  def f(dt, :d), do: Calendar.strftime(loc(dt), "%a %-d %b")
  def f(dt, :dd), do: Calendar.strftime(loc(dt), "%A, %-d %B")
  def f(dt, :i), do: Calendar.strftime(loc(dt), "%Y-%m-%d")
  def f(dt, _), do: Calendar.strftime(loc(dt), "%d.%m.%Y %H:%M")

  def to_i(nil), do: 0
  def to_i(v) when is_integer(v), do: v

  def to_i(v) when is_binary(v) do
    case Integer.parse(String.trim(v)) do
      {i, _} -> i
      _ -> 0
    end
  end

  def to_i(_), do: 0

  def blank?(nil), do: true
  def blank?(v) when is_binary(v), do: String.trim(v) == ""
  def blank?(_), do: false

  def secs(c), do: DateTime.diff(c.starts_at, now())

  def st(c) do
    s = secs(c)

    cond do
      s <= 0 -> 0
      s > (Application.get_env(:studio, :days_ahead) || 14) * 86400 -> 2
      true -> 1
    end
  end

  def mk(d, t) do
    {:ok, n} = NaiveDateTime.from_iso8601(d <> "T" <> t <> ":00")
    n |> DateTime.from_naive!(tz()) |> DateTime.shift_zone!("Etc/UTC")
  end

  def e(c), do: DateTime.add(c.starts_at, (c.duration || 75) * 60, :second)

  def wd(dt), do: Date.day_of_week(DateTime.to_date(loc(dt)))

  def pl(1, w), do: "1 " <> w
  def pl(n, w), do: "#{n} " <> w <> "s"
end
