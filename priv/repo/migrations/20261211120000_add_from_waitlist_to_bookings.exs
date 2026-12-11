defmodule Studio.Repo.Migrations.AddFromWaitlistToBookings do
  use Ecto.Migration

  # Marks bookings made by someone on the waiting list, so the owner can see
  # how many freed mats the list refilled.
  def change do
    alter table(:bookings) do
      add :from_waitlist, :boolean, null: false, default: false
    end
  end
end
