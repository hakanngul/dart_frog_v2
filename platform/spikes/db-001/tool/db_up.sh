#!/usr/bin/env bash
# Starts the three spike databases (PG 55432, MariaDB 53306, MySQL 53307).
set -euo pipefail
docker rm -f spike-pg spike-mariadb spike-mysql >/dev/null 2>&1 || true
docker run -d --name spike-pg -p 127.0.0.1:55432:5432 \
  -e POSTGRES_USER=spike -e POSTGRES_PASSWORD=spike -e POSTGRES_DB=spike \
  postgres:17-alpine >/dev/null
docker run -d --name spike-mariadb -p 127.0.0.1:53306:3306 \
  -e MARIADB_USER=spike -e MARIADB_PASSWORD=spike -e MARIADB_DATABASE=spike \
  -e MARIADB_ROOT_PASSWORD=spike mariadb:11 >/dev/null
docker run -d --name spike-mysql -p 127.0.0.1:53307:3306 \
  -e MYSQL_USER=spike -e MYSQL_PASSWORD=spike -e MYSQL_DATABASE=spike \
  -e MYSQL_ROOT_PASSWORD=spike mysql:8.4 >/dev/null

wait_for() { # name, command...
  local name=$1; shift
  for _ in $(seq 1 90); do
    if docker exec "$name" "$@" >/dev/null 2>&1; then echo "$name ready"; return 0; fi
    sleep 1
  done
  echo "$name NOT ready" >&2; return 1
}
wait_for spike-pg pg_isready -U spike -d spike
wait_for spike-mariadb mariadb -uspike -pspike spike -e 'select 1'
wait_for spike-mysql mysql -uspike -pspike spike -e 'select 1'
cat <<'ENV'
export SPIKE_PG_URL=postgres://spike:spike@localhost:55432/spike
export SPIKE_MARIADB_URL=mysql://spike:spike@localhost:53306/spike
export SPIKE_MYSQL_URL=mysql://spike:spike@localhost:53307/spike
ENV
