defmodule Studio.Schedule.Class do
  use Ecto.Schema

  import Ecto.Changeset

  schema "classes" do
    field :title, :string
    field :teacher, :string
    field :starts_at, :utc_datetime
    field :duration, :integer, default: 75
    field :capacity, :integer
    field :booked, :integer, virtual: true, default: 0

    has_many :bookings, Studio.Booking

    timestamps()
  end

  def changeset(c, a) do
    c
    |> cast(a, [:title, :teacher, :starts_at, :duration, :capacity])
    |> validate_required([:title, :teacher, :starts_at, :duration, :capacity])
    |> validate_length(:title, max: 80)
    |> validate_number(:duration, greater_than: 0, less_than_or_equal_to: 240)
    |> validate_number(:capacity, greater_than: 0, less_than_or_equal_to: 60)
  end
end
