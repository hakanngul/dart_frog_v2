# frogkit_db_conformance

Dev-only (`publish_to: none`) conformance suite for the FrogKit database
adapters. `runConformanceSuite` registers the same scenarios for every
adapter: CRUD, named and positional binding, type round-trip, transactions,
savepoints, DDL in transactions, constraint violations, errors and lifecycle.
Differences between databases are expectations derived from
`DatabaseCapabilities` (and a small per-dialect table for bool and `DateTime`
read-back), so the suite also checks the capability claims (behavior-tested except
`concurrentWriters`, which is only compared).

SQLite always runs. The other targets run when their URL is set; with
`FROGKIT_REQUIRE_POSTGRES=true` or `FROGKIT_REQUIRE_MYSQL=true` an unset URL
fails the run.

```sh
export FROGKIT_TEST_POSTGRES_URL='postgres://user:pass@127.0.0.1:5432/db?sslMode=disable'
export FROGKIT_TEST_MYSQL_URL='mysql://user:pass@127.0.0.1:3306/db?sslMode=disable'
export FROGKIT_TEST_MYSQL_DIALECT=mysql # or mariadb
dart test
```
