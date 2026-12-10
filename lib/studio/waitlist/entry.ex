defmodule Studio.Waitlist.Entry do
  use Ecto.Schema

  schema "waitlist_entries" do
    belongs_to :user, Studio.User
    belongs_to :class, Studio.Schedule.Class

    timestamps(updated_at: false)
  end
end
