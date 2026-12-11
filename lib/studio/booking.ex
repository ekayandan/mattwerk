defmodule Studio.Booking do
  use Ecto.Schema

  import Ecto.Query

  schema "bookings" do
    field :cancelled, :boolean, default: false
    field :cancelled_at, :utc_datetime
    field :checked_in_at, :utc_datetime
    field :from_waitlist, :boolean, default: false

    belongs_to :user, Studio.User
    belongs_to :class, Studio.Schedule.Class

    timestamps()
  end

  def q(cid), do: from(b in __MODULE__, where: b.class_id == ^cid and b.cancelled == false)
  def n(cid), do: Studio.Repo.one(from b in q(cid), select: count(b.id))
end
