defmodule Studio.User do
  use Ecto.Schema

  import Ecto.Query

  alias Studio.Repo

  schema "users" do
    field :name, :string
    field :email, :string
    field :hashed_password, :string
    field :role, :string, default: "member"
    field :no_mail, :boolean, default: false

    has_many :bookings, Studio.Booking

    timestamps()
  end

  def get(nil), do: nil
  def get(id), do: Repo.get(__MODULE__, id)

  def auth(email, pw) do
    e = String.downcase(String.trim(email || ""))
    u = Repo.one(from x in __MODULE__, where: fragment("lower(?)", x.email) == ^e, limit: 1)

    cond do
      is_nil(u) ->
        Pbkdf2.no_user_verify()
        nil

      Pbkdf2.verify_pass(pw || "", u.hashed_password) ->
        u

      true ->
        nil
    end
  end

  def owner?(%{role: "owner"}), do: true
  def owner?(_), do: false

  def first(%{name: n}) when is_binary(n), do: n |> String.split(" ") |> List.first()
  def first(_), do: ""
end
