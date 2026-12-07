defmodule Studio.Repo.Migrations.CreateClasses do
  use Ecto.Migration

  def change do
    create table(:classes) do
      add :title, :string
      add :teacher, :string
      add :starts_at, :utc_datetime
      add :duration, :integer, default: 75
      add :capacity, :integer

      timestamps()
    end

    create index(:classes, [:starts_at])
  end
end
