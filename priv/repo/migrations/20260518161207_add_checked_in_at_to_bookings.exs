defmodule Studio.Repo.Migrations.AddCheckedInAtToBookings do
  use Ecto.Migration

  def change do
    alter table(:bookings) do
      add :checked_in_at, :utc_datetime
    end
  end
end
