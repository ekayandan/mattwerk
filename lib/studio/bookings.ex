defmodule Studio.Bookings do
  @moduledoc """
  Booking and cancelling. Returns `{:ok, booking}` or `{:error, reason}`.

  Reasons: `:not_found`, `:full`, `:started`, `{:not_open, opens_at}`,
  `{:blocked, until}`.
  """

  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Utils
  alias Studio.Schedule.Class

  def book(user, class_id) do
    case Repo.get(Class, Utils.to_i(class_id)) do
      nil -> {:error, :not_found}
      c -> book(user, c, Utils.now())
    end
  end

  defp book(u, c, now) do
    with :ok <- check_blocked(u, now),
         :ok <- check_started(c, now),
         :ok <- check_open(c, now),
         :ok <- check_capacity(c) do
      {:ok, b} = Repo.insert(%Booking{user_id: u.id, class_id: c.id, cancelled: false})

      if DateTime.diff(c.starts_at, now) > 86400 do
        Studio.ReminderScheduler.add(b.id, c.starts_at)
      end

      Studio.Waitlist.remove(u.id, c.id)
      Studio.Schedule.pub(c.id)
      {:ok, b}
    end
  end

  @doc "Cancels the user's own active booking. Anything else is `{:error, :not_found}`."
  def cancel(user, booking_id) do
    b =
      Repo.one(
        from b in Booking,
          where:
            b.id == ^Utils.to_i(booking_id) and b.user_id == ^user.id and b.cancelled == false
      )

    if b do
      {:ok, b} =
        b |> Ecto.Changeset.change(%{cancelled: true, cancelled_at: Utils.now()}) |> Repo.update()

      Studio.ReminderScheduler.del(b.id)
      Studio.Schedule.pub(b.class_id)
      Studio.Waitlist.spot_opened(b.class_id)
      {:ok, b}
    else
      {:error, :not_found}
    end
  end

  @doc "Number of active bookings of a class."
  def count(class_id), do: Booking.n(class_id)

  @doc "The user's latest active booking for a class, or nil."
  def mine(user, class_id) do
    Repo.one(
      from b in Booking.q(class_id),
        where: b.user_id == ^user.id,
        order_by: [desc: b.id],
        limit: 1
    )
  end

  @doc "Date until which the user is blocked from booking, or nil."
  def blocked_until(user) do
    case check_blocked(user, Utils.now()) do
      {:error, {:blocked, t}} -> t
      _ -> nil
    end
  end

  defp check_blocked(u, now) do
    late =
      Repo.all(
        from b in Booking,
          join: k in Class,
          on: k.id == b.class_id,
          where: b.user_id == ^u.id and b.cancelled == true and not is_nil(b.cancelled_at),
          where:
            b.cancelled_at >
              ^DateTime.add(now, -Application.get_env(:studio, :strike_days) * 86400, :second),
          order_by: [desc: b.cancelled_at],
          select: {b.cancelled_at, k.starts_at}
      )
      |> Enum.filter(fn {a, s} ->
        DateTime.diff(s, a) < Application.get_env(:studio, :late_hours) * 3600
      end)

    block = Application.get_env(:studio, :block_days) * 86400

    with true <- length(late) >= Application.get_env(:studio, :strikes),
         {last, _} = hd(late),
         true <- DateTime.diff(now, last) < block do
      {:error, {:blocked, DateTime.add(last, block, :second)}}
    else
      _ -> :ok
    end
  end

  defp check_started(c, now) do
    if DateTime.compare(c.starts_at, now) == :gt, do: :ok, else: {:error, :started}
  end

  defp check_open(c, now) do
    if DateTime.diff(c.starts_at, now) <= 14 * 86400,
      do: :ok,
      else: {:error, {:not_open, DateTime.add(c.starts_at, -14 * 86400, :second)}}
  end

  defp check_capacity(c) do
    if Booking.n(c.id) < c.capacity, do: :ok, else: {:error, :full}
  end
end
