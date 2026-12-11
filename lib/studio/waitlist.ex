defmodule Studio.Waitlist do
  @moduledoc """
  Waiting list for full classes. Does not touch booking counts.

  Join reasons: `:not_found`, `:started`, `{:not_open, opens_at}`, `:not_full`,
  `:already_booked`, `:already_on_list`.
  """

  import Ecto.Query, except: [join: 3]

  require Logger

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Bookings
  alias Studio.Notifier
  alias Studio.Schedule
  alias Studio.Schedule.Class
  alias Studio.Utils
  alias Studio.Waitlist.Entry

  def join(user, class_id) do
    case Repo.get(Class, Utils.to_i(class_id)) do
      nil -> {:error, :not_found}
      c -> join(user, c, Utils.now())
    end
  end

  defp join(u, c, now) do
    with :ok <- check_open(c, now),
         :ok <- check_full(c),
         :ok <- check_not_booked(u, c) do
      case Repo.insert(%Entry{user_id: u.id, class_id: c.id}, on_conflict: :nothing) do
        {:ok, %{id: nil}} ->
          {:error, :already_on_list}

        {:ok, e} ->
          Schedule.pub(c.id)
          {:ok, e}
      end
    end
  end

  @doc "Removes the user's own entry. `{:error, :not_found}` if there is none."
  def leave(user, class_id) do
    case remove(user.id, class_id) do
      0 -> {:error, :not_found}
      _ -> {:ok, :left}
    end
  end

  @doc "Deletes the entry (used when the user books). Returns the number deleted."
  def remove(user_id, class_id) do
    {n, _} =
      Repo.delete_all(
        from e in Entry, where: e.user_id == ^user_id and e.class_id == ^Utils.to_i(class_id)
      )

    if n > 0, do: Schedule.pub(Utils.to_i(class_id))
    n
  end

  def on_list?(user, class_id),
    do: Repo.exists?(from e in Entry, where: e.user_id == ^user.id and e.class_id == ^class_id)

  @doc "Entries of a class, oldest first, with the user."
  def list(class_id) do
    Repo.all(
      from e in Entry, where: e.class_id == ^class_id, order_by: [asc: e.id], preload: [:user]
    )
  end

  @doc "`{entry, class}` pairs of the user for classes that have not started."
  def for_user(user) do
    Repo.all(
      from e in Entry,
        join: c in Class,
        on: c.id == e.class_id,
        where: e.user_id == ^user.id and c.starts_at > ^Utils.now(),
        order_by: [asc: c.starts_at, asc: e.id],
        select: {e, c}
    )
  end

  @doc """
  A mat opened up: notify the list without holding up the caller (cancel or
  class edit). Runs in a supervised task; set `config :studio, :waitlist_async`
  to false to run inline (tests). Like reminder timers, lost on restart.
  """
  def spot_opened_async(class_id) do
    if Application.get_env(:studio, :waitlist_async, true) do
      Task.Supervisor.start_child(Studio.TaskSup, fn -> spot_opened(class_id) end)
      :ok
    else
      spot_opened(class_id)
    end
  end

  @doc "A mat opened up: tell the people the strategy picks. Never raises."
  def spot_opened(class_id) do
    c = Repo.get(Class, class_id)

    if c && DateTime.compare(c.starts_at, Utils.now()) == :gt && Booking.n(c.id) < c.capacity do
      strategy =
        Application.get_env(:studio, :waitlist_strategy, Studio.Waitlist.Strategy.Everyone)

      c
      |> then(&strategy.recipients(&1, list(&1.id)))
      |> Enum.reject(&Bookings.blocked_until(&1.user))
      |> Enum.each(fn e ->
        case Notifier.spot_opened(e.user, c) do
          :ok -> :ok
          err -> Logger.warning("waitlist notify failed for user #{e.user_id}: #{inspect(err)}")
        end
      end)
    end

    :ok
  rescue
    e ->
      Logger.error("waitlist spot_opened failed: #{Exception.message(e)}")
      :ok
  end

  defp check_open(c, now) do
    cond do
      DateTime.compare(c.starts_at, now) != :gt ->
        {:error, :started}

      DateTime.diff(c.starts_at, now) > 14 * 86400 ->
        {:error, {:not_open, DateTime.add(c.starts_at, -14 * 86400, :second)}}

      true ->
        :ok
    end
  end

  defp check_full(c), do: if(Booking.n(c.id) >= c.capacity, do: :ok, else: {:error, :not_full})

  defp check_not_booked(u, c),
    do: if(Bookings.mine(u, c.id), do: {:error, :already_booked}, else: :ok)
end
