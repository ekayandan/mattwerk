defmodule Studio.Repo.Migrations.AddNoMailToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :no_mail, :boolean, default: false
    end
  end
end
