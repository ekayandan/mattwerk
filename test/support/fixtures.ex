defmodule Studio.Fixtures do
  alias Studio.Repo

  def user(a \\ %{}) do
    n = System.unique_integer([:positive])

    Repo.insert!(
      struct(
        Studio.User,
        Map.merge(
          %{
            name: "User #{n}",
            email: "u#{n}@example.com",
            hashed_password: Pbkdf2.hash_pwd_salt("secret"),
            role: "member"
          },
          Map.new(a)
        )
      )
    )
  end

  def owner, do: user(%{role: "owner", name: "Lena Brandt"})

  def class(a \\ %{}) do
    Repo.insert!(
      struct(
        Studio.Schedule.Class,
        Map.merge(
          %{
            title: "Vinyasa Flow",
            teacher: "Lena",
            starts_at: at(2),
            duration: 75,
            capacity: 3
          },
          Map.new(a)
        )
      )
    )
  end

  def booking(u, c, a \\ %{}) do
    Repo.insert!(struct(Studio.Booking, Map.merge(%{user_id: u.id, class_id: c.id}, Map.new(a))))
  end

  def at(days),
    do: DateTime.add(DateTime.truncate(DateTime.utc_now(), :second), days * 86400, :second)

  def noon, do: Studio.Schedule.conv(Studio.Schedule.td(), ~T[12:00:00])
end
