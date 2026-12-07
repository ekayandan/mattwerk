defmodule Studio.Repo.Migrations.AddCancelledToBookings do
  use Ecto.Migration

  def change do
    alter table(:bookings) do
      add :cancelled, :boolean, default: false
    end
  end
end
