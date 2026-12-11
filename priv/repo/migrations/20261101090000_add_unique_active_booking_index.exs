defmodule Studio.Repo.Migrations.AddUniqueActiveBookingIndex do
  use Ecto.Migration

  def up do
    # Seed/production data may hold several active bookings of one member for one class.
    # Keep one (checked-in first, else oldest) and soft-cancel the rest. cancelled_at stays
    # NULL on purpose: only cancellations with a timestamp count as late-cancel strikes.
    execute """
    UPDATE bookings SET cancelled = true
    WHERE id IN (
      SELECT id FROM (
        SELECT id,
               row_number() OVER (
                 PARTITION BY user_id, class_id
                 ORDER BY (checked_in_at IS NULL), id
               ) AS rn
        FROM bookings
        WHERE cancelled = false
      ) d
      WHERE d.rn > 1
    )
    """

    create unique_index(:bookings, [:user_id, :class_id],
             where: "cancelled = false",
             name: :bookings_user_class_active_index
           )
  end

  def down do
    drop index(:bookings, [:user_id, :class_id], name: :bookings_user_class_active_index)
  end
end
