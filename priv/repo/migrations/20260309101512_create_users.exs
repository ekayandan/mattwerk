defmodule Studio.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :name, :string
      add :email, :string, null: false
      add :hashed_password, :string
      add :role, :string, default: "member"

      timestamps()
    end

    create unique_index(:users, [:email])
  end
end
