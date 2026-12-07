defmodule Studio.Repo.Migrations.CreateBookings do
  use Ecto.Migration

  def change do
    create table(:bookings) do
      add :user_id, references(:users, on_delete: :delete_all)
      add :class_id, references(:classes, on_delete: :delete_all)

      timestamps()
    end

    create index(:bookings, [:user_id])
    create index(:bookings, [:class_id])
  end
end
