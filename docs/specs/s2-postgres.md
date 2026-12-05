# S2 - DB-003 PostgreSQL adapter (`frogkit_db_postgres`)

Refs: ADR-002, ADR-009 (raw SPI + `postgres` 3.7), DB-001 spike results (sections 2, 4), DoD (general + Database).

## Requirements

### Scope
Prerequisite (not part of S2): DB-003 builds on the hardened `TransactionalConnection` from the separate core-hardening change, which lands on `development` before S2 implementation starts: re-entrancy set, active-tx guard, tx-local statement serialization, broken-session after a failed rollback, BEGIN/COMMIT failures as `TransactionException`. S2 makes no change to `frogkit_db_core`.

1. New package `packages/frogkit_db_postgres` (deps: `frogkit_db_core`, `postgres: ^3.7.0`; dev: `test`): single-session `PostgresConnection`, thin pooled `PostgresPool`, config/URL open, binding, value normalisation, error mapping, capabilities, lifecycle.
2. Unit tests for pure logic, integration tests against real PostgreSQL, CI job with a postgres service container.

### Out of scope
MySQL/MariaDB/SQLite adapters (DB-004/005), conformance suite (DB-009), migrations, ORM/query builder, SSL/TLS config beyond a `sslMode` URL parameter, pool tuning beyond `maxConnections`, publishing, pg-specific types (arrays, ranges, intervals): pass through unchanged, documented.

### Acceptance criteria
1. `PostgresConnection.open(url)` and `PostgresPool.open(url, {maxConnections})` accept `postgres://user:pass@host:port/db` (query `sslMode=disable|require|verifyFull`, default `require`; session time zone forced to UTC). Bad host/port/password throw `ConnectionException` (SQLSTATE 28xxx and 08xxx, `SocketException`, driver connection-closed errors all map to it).
2. `PostgresConnection extends TransactionalConnection`; commit, rollback, savepoints work; concurrent transactions serialize.
3. `PostgresPool implements DatabaseConnection`: `execute` and `transaction` (with savepoints) run on pooled sessions, concurrently; `close()` is idempotent, waits for in-flight work, then `execute` throws `ConnectionException`. A transaction that throws releases its session (pool still serves `maxConnections` further transactions).
4. Binding: `named` (`@name`, via `Sql.named`) and `positional` (`$1..$n`) both work; both together throw `ArgumentError` (core behaviour); no SQL interpolation anywhere in the adapter.
5. Outbound values are normalised to core types: `DateTime` always UTC, `bool`, `int`, `double`, `String`, `Uint8List`, `null`. Inbound `DateTime` is converted `toUtc()` before binding. Other driver types pass through unchanged (documented in README). `QueryResult.affectedRows` is filled; `lastInsertId` is null (use `RETURNING`).
6. Error mapping by SQLSTATE: 23505/23502/23503/23514 -> `ConstraintViolationException` (kind unique/notNull/foreignKey/check; other 23xxx -> `unknown`); 40001/40P01 -> `TransactionException(retryable: true)`; 08xxx/28xxx/57P01/57P03 -> `ConnectionException`; everything else -> `QueryException`; `code` always the SQLSTATE; `cause` the driver error. `message` never contains bound values: it is built by the adapter (constraint violations: kind + constraint name only; classes 42 and 08/28: driver `message` only; all other classes: generic text plus code). Driver `detail` is never used.
7. Capabilities: dialect `postgres`, `dollarNumbered`, transactionalDdl, returning, savepoints, concurrentWriters true; lastInsertId false. Same for connection and pool.
8. Leak/shutdown tests: (a) after many committed, rolled-back and failing transactions and `close()`, the server shows no leftover sessions of that test app (`pg_stat_activity` by `application_name`); (b) `close()` called while a statement is running lets it finish, later calls throw `ConnectionException`; (c) a backend killed with `pg_terminate_backend` surfaces `ConnectionException` on the next call.
9. Integration tests skip (with a clear reason) when `FROGKIT_TEST_POSTGRES_URL` is unset; CI sets it from a service container and the job fails if tests are skipped there.
10. CI: format, analyze, unit tests green for the new package via the existing matrix; a new integration job enforces 100% line coverage across all of `lib/` (unit + integration).
11. README (usage, URL format, pool vs single, capabilities, type mapping, running integration tests locally with the Docker command, error-message policy), CHANGELOG, LICENSE, analysis_options, version `0.1.0-dev.1`.

## Technical design

### Decision: pooled variant included now
Include `PostgresPool`, small and separate. Reason: the sprint exit criteria and DB-003 AC explicitly name pool/lifecycle and connection leak tests; downstream jobs (JOB-002) and servers need concurrency; the `postgres` `Pool` already provides `execute`/`runTx`/`close`, so the adapter is a thin wrapper (core's README says pools must not reuse `TransactionalConnection` for the pool itself). The single-session class stays the base for tests, scripts and migrations. Document: a pool with `maxConnections: 1` deadlocks on nested connection use inside a transaction (caller must use `tx`).

### Core dependency
No core change in S2. The adapter relies on the hardened `TransactionalConnection` (see Scope); the developer reads its current code on `development` and must not work around or duplicate its guards. `PostgresPool`'s private `Transaction` mirrors the same semantics (inactive tx throws `TransactionException`, BEGIN/COMMIT failures map to `TransactionException`).

### New package files (`packages/frogkit_db_postgres/`)
- `pubspec.yaml`, `analysis_options.yaml` (`include: ../../analysis_options.yaml`), `README.md`, `CHANGELOG.md`, `LICENSE` (copy from `frogkit_db_core`); add the package to root `/pubspec.yaml` workspace list.
- `lib/frogkit_db_postgres.dart`: exports `PostgresConnection`, `PostgresPool`, `PostgresConfig`; `mapPgError` is not exported.
- Pure files (100% unit-tested, no live DB; signatures fixed here so work can be parallel):
  - `lib/src/postgres_config.dart`: `PostgresConfig.parse(String url, {int maxConnections = 5, String applicationName = 'frogkit'})` -> holds host, port (default 5432), database, user, password (percent-decoded), sslMode, application name; exposes `toEndpoint()` and `toSettings()` (UTC time zone, application name, sslMode). Invalid URL -> `ArgumentError` (message must not echo the password).
  - `lib/src/error_mapper.dart`: `DatabaseException mapSqlState({required String code, required String message, String? constraintName, Object? cause})` (the table in AC 6) and `DatabaseException mapPgError(Object error)` which extracts code/message/constraint from `pg.ServerException`, maps `SocketException`/`pg.PgException`/other to `ConnectionException`/`QueryException`. Unit tests drive `mapSqlState`; `mapPgError` branches that need a real `ServerException` are covered by integration tests.
  - `lib/src/value_mapper.dart`: `Object? normalizeValue(Object? v)` (outbound), `Object? prepareParam(Object? v)` (inbound: DateTime `toUtc`, others unchanged), `QueryResult toQueryResult(pg.Result r)`.
- Driver glue (covered by integration tests only):
  - `lib/src/postgres_connection.dart`: `PostgresConnection extends TransactionalConnection`; `static Future<PostgresConnection> open(String url)` (errors via `mapPgError`); `executeOnSession` chooses `Sql.named` / positional / no params; `closeSession` closes the driver connection.
  - `lib/src/postgres_pool.dart`: `PostgresPool implements DatabaseConnection`; `static Future<PostgresPool> open(String url, {int maxConnections})` (`Pool.withEndpoints`); `transaction` via `runTx` with a private `Transaction` implementation (own savepoint counter, active flag, same SQL and error mapping as the core base); `close()` idempotent, awaits in-flight work.
  Shared execute helper (named/positional/none + error mapping) lives in `value_mapper.dart` or a small `session_executor.dart`, used by both classes.

### Tests (`packages/frogkit_db_postgres/test/`, 2-4 per feature, no others)
Unit (always run):
1. `error_mapper_test.dart`: SQLSTATE table (constraint kinds, retryable 40001/40P01, connection classes, fallthrough), and message never contains a supplied value/detail.
2. `value_mapper_test.dart` + `postgres_config_test.dart`: normalisation, param preparation, URL parsing (defaults, percent-decoding, bad URL does not leak the password).

Integration (`test/integration/postgres_integration_test.dart`, helper `test/integration/support.dart` reading `FROGKIT_TEST_POSTGRES_URL`; every test uses its own table/schema names with a random suffix and `application_name` `frogkit_it_<id>`):
3. CRUD + binding + types on connection and pool: `@name` and `$n`, types round-trip normalised (timestamptz UTC, bool, bytea, null, numeric/json pass-through), `RETURNING`, `affectedRows`.
4. Transactions + errors: commit, rollback, savepoint rollback, transactional DDL, real 23505/23502/23503/23514/42601, retryable 40001 raised via `DO $$ BEGIN RAISE EXCEPTION USING ERRCODE='40001'; END $$`, mapped message has no bound value; wrong port/password -> `ConnectionException`.
5. Lifecycle: AC 3 and 8 (leak check, in-flight close, killed backend, pool recovers after failing transactions, pool concurrency with `pg_sleep`).

Local run: `FROGKIT_TEST_POSTGRES_URL=postgres://spike:spike@localhost:55432/spike?sslMode=disable dart test` in the package dir (against the `spike-pg` container); documented in README.

### CI (`.github/workflows/frogkit_packages.yaml`)
- Existing `build` matrix keeps running for the new package (unit tests, integration skipped). It cannot add service containers, and glue files are not covered there, so pass the reusable workflow's coverage-exclude input only for this package (value conditional on `matrix.package`) listing `lib/src/postgres_connection.dart`, `lib/src/postgres_pool.dart` (and the shared executor file if separate). Justification, written in a workflow comment: those files are covered by the integration job below, which enforces 100% on everything. The developer must verify the exact input name in `very_good_workflows@v2` `dart_package.yml`; if no exclude input exists, fall back to `min_coverage` for this package only, with the same comment.
- New job `postgres_integration` in the same file: `runs-on: ubuntu-latest`, `services.postgres` = `postgres:17-alpine` with `POSTGRES_USER/PASSWORD/DB` and a `pg_isready` health check, port 5432; steps: checkout (same pinned SHA, `persist-credentials: false`), `dart-lang/setup-dart` (pinned; match the SDK used by the reusable workflow), `dart pub get`, then in the package dir `dart test --coverage` with `FROGKIT_TEST_POSTGRES_URL` set, convert to lcov, and fail below 100% for the whole `lib/`. The job also fails if the integration tests were skipped (e.g. a test that asserts the env var is set when `CI=true`). Existing path filters suffice.
- `permissions` stay `contents: read`.

### Order and parallelism
Precondition: the core-hardening change is on `development` and merged into `sef/s2-postgres`.
Wave 1 (parallel, disjoint files):
- Dev B: scaffold + pure files + unit tests (`packages/frogkit_db_postgres/{pubspec.yaml,analysis_options.yaml,LICENSE,CHANGELOG.md,lib/frogkit_db_postgres.dart,lib/src/postgres_config.dart,lib/src/error_mapper.dart,lib/src/value_mapper.dart,test/*_test.dart}`, root `/pubspec.yaml`). The barrel exports only the pure-API items; Dev C adds the glue exports.
- Dev D: CI (`.github/workflows/frogkit_packages.yaml`).
Wave 2 (after Dev B): Dev C: `lib/src/postgres_connection.dart`, `lib/src/postgres_pool.dart`, shared executor, `test/integration/**`, `README.md`, barrel export lines.
Then: Verifier (unit tests, integration against `spike-pg`, analyze, format, coverage), Reviewer. QA not applicable (no UI).

### Owner-only items
Pub.dev name check for `frogkit_db_postgres` via `platform/tool/check_pub_names.sh` (agents may run the script; reserving/publishing is the owner's). Add the new `postgres_integration` job to branch-protection required checks. No publishing in this sprint.

## Open questions
1. Default `sslMode` when absent from the URL: recommend `require` (safe default; local/CI URLs set `sslMode=disable`) rather than the spike's `disable`.
2. `numeric` and `json(b)` outbound values: recommend pass through whatever the driver returns, document it, and normalise in DB-009 only if the conformance suite needs it.
3. Pool `close()`: recommend graceful (waits for in-flight, no `force`), matching single-session behaviour.
4. Coverage gate for glue files: recommend exclude in the matrix job plus a 100% gate in the integration job (as specified), instead of lowering the threshold.
5. Integration job SDK/runner setup: recommend `dart-lang/setup-dart` pinned by SHA with the same Dart as the reusable workflow, rather than a container job.

## Şef decisions (2026-12-05)
- OQ1–OQ5: recommended defaults accepted (sslMode=require default; numeric/json passed through and documented; graceful pool close; exclude glue in matrix job + 100% gate in integration job; setup-dart pinned by SHA, no container job).
- Precondition: merge `sef/core-hardening` (via `development`) into `sef/s2-postgres` before Wave 2.
