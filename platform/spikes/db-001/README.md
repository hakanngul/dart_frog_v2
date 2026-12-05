# DB-001 spike (throwaway)

Compares two approaches on the same scenarios S1-S6 (see `platform/docs/specs/s1-database.md`):

- `raw_spi/`: approach A, thin own SPI over `postgres`, `sqlite3`, `mysql_dart`.
- `orm_ormed/`: approach B, `ormed`.

Both are standalone Dart packages, not workspace members. Each has its own
`pubspec.lock` (committed). Requires Docker and Dart >= 3.5.

## Databases

| DB | Image | Port | Env var |
|---|---|---|---|
| PostgreSQL | `postgres:17-alpine` | 55432 | `SPIKE_PG_URL=postgres://spike:spike@localhost:55432/spike` |
| MariaDB | `mariadb:11` | 53306 | `SPIKE_MARIADB_URL=mysql://spike:spike@localhost:53306/spike` |
| MySQL | `mysql:8.4` | 53307 | `SPIKE_MYSQL_URL=mysql://spike:spike@localhost:53307/spike` |
| SQLite | temp file and `:memory:` | - | none (always runs) |

User/password/database are `spike`/`spike`/`spike`. A DB group is skipped when its env var is unset.

## Run

```sh
cd platform/spikes/db-001
tool/db_up.sh                       # starts containers, waits until ready, prints exports
export SPIKE_PG_URL=postgres://spike:spike@localhost:55432/spike
export SPIKE_MARIADB_URL=mysql://spike:spike@localhost:53306/spike
export SPIKE_MYSQL_URL=mysql://spike:spike@localhost:53307/spike

cd raw_spi && dart pub get && dart test -r expanded     # S5/S6 results are printed as "S5 RESULT"/"S6 RESULT"
cd ../orm_ormed && dart pub get && dart test            # see that package for details
cd .. && tool/db_down.sh            # removes the containers
```

## Notes (raw_spi)

- `bin/smoke.dart` is a tiny runnable for the compile check. `dart compile exe`
  refuses packages with build hooks (`sqlite3`); use
  `dart build cli -t bin/smoke.dart -o <dir>` instead (bundle with a `.so` next to the exe).
- `raw_spi/.gitignore` un-ignores `pubspec.lock` (the repo root ignores it).
