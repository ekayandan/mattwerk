defmodule Studio.Repo.Migrations.CreateWaitlistEntries do
  use Ecto.Migration

  def change do
    create table(:waitlist_entries) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :class_id, references(:classes, on_delete: :delete_all), null: false

      timestamps(updated_at: false)
    end

    create unique_index(:waitlist_entries, [:user_id, :class_id])
    create index(:waitlist_entries, [:class_id])
  end
end
