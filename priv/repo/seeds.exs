alias Studio.Repo
alias Studio.User
alias Studio.Booking
alias Studio.Schedule.Class

rd = fn n ->
  [h | t] =
    [:code.priv_dir(:studio), "repo", "seed", n]
    |> Path.join()
    |> File.read!()
    |> String.split(["\r\n", "\n"], trim: true)

  k = String.split(h, ",")
  Enum.map(t, fn l -> k |> Enum.zip(String.split(l, ",")) |> Map.new() end)
end

i = &String.to_integer/1
tz = Application.get_env(:studio, :tz)
now = DateTime.truncate(DateTime.utc_now(), :second)
nn = DateTime.to_naive(now)
mon = now |> DateTime.shift_zone!(tz) |> DateTime.to_date() |> Date.beginning_of_week()
pw = Pbkdf2.hash_pwd_salt("namaste")

Repo.delete_all(Booking)
Repo.delete_all(Class)
Repo.delete_all(User)

us =
  Enum.map(rd.("users.csv"), fn r ->
    t = NaiveDateTime.add(nn, -(420 - i.(r["id"]) * 3) * 86400 - i.(r["id"]) * 977, :second)

    %{
      id: i.(r["id"]),
      name: r["name"],
      email: r["email"],
      role: r["role"],
      no_mail: r["no_mail"] == "1",
      hashed_password: pw,
      inserted_at: t,
      updated_at: t
    }
  end)

Repo.insert_all(User, us, log: false)

rs = rd.("classes.csv")

cs =
  Enum.map(rs, fn r ->
    d = Date.add(mon, i.(r["week"]) * 7 + i.(r["dow"]))
    {:ok, t} = Time.from_iso8601(r["time"] <> ":00")
    s = d |> DateTime.new!(t, tz) |> DateTime.shift_zone!("Etc/UTC")
    a = s |> DateTime.add(-30 * 86400, :second) |> DateTime.to_naive()
    a = if NaiveDateTime.compare(a, nn) == :gt, do: nn, else: a

    %{
      id: i.(r["id"]),
      title: r["title"],
      teacher: r["teacher"],
      starts_at: s,
      duration: i.(r["duration"]),
      capacity: i.(r["capacity"]),
      inserted_at: a,
      updated_at: a,
      w: i.(r["week"])
    }
  end)

Repo.insert_all(Class, Enum.map(cs, &Map.delete(&1, :w)), log: false)

mx = cs |> Enum.map(& &1.w) |> Enum.max()
id0 = cs |> Enum.map(& &1.id) |> Enum.max()
l = Enum.filter(cs, &(&1.w == mx))

more =
  for k <- 1..24, {c, j} <- Enum.with_index(l, 1) do
    c
    |> Map.delete(:w)
    |> Map.merge(%{
      id: id0 + (k - 1) * length(l) + j,
      starts_at: DateTime.add(c.starts_at, k * 7 * 86400, :second),
      inserted_at: nn,
      updated_at: nn
    })
  end

Repo.insert_all(Class, more, log: false)

m = Map.new(cs, &{&1.id, &1})

bs =
  rd.("bookings.csv")
  |> Enum.map(fn r ->
    c = m[i.(r["class"])]
    at = DateTime.add(c.starts_at, -i.(r["booked"]), :second)

    {x, xa} =
      case r["cancelled"] do
        "" ->
          {false, nil}

        "-" ->
          {true, nil}

        v ->
          t = DateTime.add(c.starts_at, -i.(v), :second)
          if DateTime.compare(t, now) == :gt, do: {false, nil}, else: {true, t}
      end

    ci =
      case r["checkin"] do
        "" ->
          nil

        v ->
          t = DateTime.add(c.starts_at, i.(v), :second)
          if DateTime.compare(t, now) == :gt, do: nil, else: t
      end

    u =
      if xa,
        do: DateTime.to_naive(xa),
        else: if(ci, do: DateTime.to_naive(ci), else: DateTime.to_naive(at))

    {at,
     %{
       user_id: i.(r["user"]),
       class_id: c.id,
       cancelled: x,
       cancelled_at: xa,
       checked_in_at: ci,
       inserted_at: DateTime.to_naive(at),
       updated_at: u
     }}
  end)
  |> Enum.filter(fn {at, _} -> DateTime.compare(at, now) != :gt end)
  |> Enum.sort_by(fn {at, b} -> {DateTime.to_unix(at), b.class_id, b.user_id} end)
  |> Enum.map(&elem(&1, 1))

# The CSV holds several active bookings of one member for one class; the unique index on
# active (user_id, class_id) forbids that. Same rule as the migration: keep the checked-in
# one, else the oldest; soft-cancel the rest with cancelled_at nil (no late-cancel strike).
keep =
  bs
  |> Enum.with_index()
  |> Enum.reject(fn {b, _} -> b.cancelled end)
  |> Enum.group_by(fn {b, _} -> {b.user_id, b.class_id} end)
  |> Map.values()
  |> Enum.map(fn g ->
    g |> Enum.sort_by(fn {b, i} -> {is_nil(b.checked_in_at), i} end) |> hd() |> elem(1)
  end)
  |> MapSet.new()

bs =
  bs
  |> Enum.with_index()
  |> Enum.map(fn {b, i} ->
    if b.cancelled or MapSet.member?(keep, i), do: b, else: %{b | cancelled: true}
  end)

bs |> Enum.chunk_every(1000) |> Enum.each(&Repo.insert_all(Booking, &1, log: false))

for t <- ["users", "classes", "bookings"] do
  Repo.query!("select setval(pg_get_serial_sequence('#{t}', 'id'), (select max(id) from #{t}))")
end
