# Mattwerk

Mattwerk is the booking app of Studio Linde. Members book classes from their phone. Lena manages the timetable and checks people in.

## Run it

You need Elixir 1.17 or newer and PostgreSQL. If you have no PostgreSQL, `docker compose up -d` starts one.

    mix setup
    mix phx.server

Then open http://localhost:4444

The database login is `postgres` / `postgres` on `localhost`. Set `PGUSER`, `PGPASSWORD`, `PGHOST` or `PGPORT` to change it.

## Logins

Every seeded account has the password `namaste`.

| Who | Email |
| --- | --- |
| Lena, owner | lena@studiolinde.example |
| Mira, member | mira.albers@example.com |
| Jonas, member | jonas.weber@example.com |

The other members are in `priv/repo/seed/users.csv`.

## Data

`mix ecto.reset` drops the database and loads the seed data again. The seed data moves with today's date.

## Tests

    mix test

## Mail

No mail is sent in development. Sent mail shows up at http://localhost:4444/dev/mailbox
