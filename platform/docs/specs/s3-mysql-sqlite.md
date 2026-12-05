# S3 - DB-004 MySQL/MariaDB adapter, DB-005 SQLite adapter, DB-009 conformance suite

Refs: ADR-002, ADR-009 (raw SPI; drivers `mysql_dart` 4.0.1, fallback `mysql_client_plus`; `sqlite3` 3.9.2), DB-001 spike results, DoD (general + Database), `platform/docs/specs/s2-postgres.md` and the S2 review notes in `platform/PROJECT_MEMORY.md` (lessons below are binding).

## Requirements

### Scope
1. `packages/frogkit_db_mysql`: `MysqlConnection` (single session), `MysqlPool`, `MysqlConfig`, `@name` rewrite, value normalization, errno mapping, capabilities, lifecycle, support matrix (MySQL 8.4, MariaDB 11.8).
2. `packages/frogkit_db_sqlite`: `SqliteConnection` (file-backed and in-memory), value normalization, extended-result-code mapping, capabilities, lifecycle.
3. `packages/frogkit_db_conformance` (dev-only, `publish_to: none`): shared scenarios run against PostgreSQL, MySQL, MariaDB and SQLite; differences asserted through capabilities.
4. CI: matrix picks up the new packages; new `mysql_integration` job (MySQL + MariaDB legs); conformance runs in `postgres_integration`, `mysql_integration` and the matrix (SQLite).

### Binding rules from S1/S2 (apply to both adapters)
- Every session, pooled ones included, extends core `TransactionalConnection`. No adapter re-implements BEGIN/COMMIT/savepoint orchestration (the PG `PostgresSession` + `_PooledSession` pattern is the template).
- Error mapping uses codes only (errno / extended result code), never message text. Messages are built by the adapter and never contain bound values or driver detail. Connection-vs-query classification is explicit (code table plus "session still open" flag, as in PG `mapPgError(sessionOpen:)`). Pool acquisition failures become `ConnectionException`; errors thrown by the caller's callback pass through unchanged (PG `_withSession` `acquired` flag pattern).
- Silent rollback is detected at COMMIT where the database allows it (see AC 6 and AC 13).
- No SQL string interpolation of values anywhere.

### Out of scope
Core (`frogkit_db_core`) changes: if a core gap blocks an AC, stop and report. Migrations (DB-006), query builder, SQLite background isolate / async I/O, WAL or other journal-mode options, SQLCipher, web/wasm SQLite, MySQL Unix sockets, multi-statement queries, result streaming, retry helpers, `mysql_client_plus` implementation (only if `mysql_dart` hits a blocker, then report first), publishing.

### Acceptance criteria

DB-004 MySQL/MariaDB
1. `MysqlConnection.open(url)` and `MysqlPool.open(url, {maxConnections = 5})` accept `mysql://user:pass@host:port/db` and `mariadb://...` (port default 3306, password percent-decoded, query `sslMode=disable|require|verifyFull`, default `require`). `require` = TLS without certificate verification, `verifyFull` = TLS with verification, `disable` = plain TCP (only mode that sets `allowPublicKeyRetrieval`). Invalid URL -> `ArgumentError` that does not echo the password. Wrong host/port/password/database -> `ConnectionException`.
2. Every session runs `SET time_zone = '+00:00'` right after connect (pool: driver `timeZone` option or `onConnectionOpen`). Dialect is detected once at open from `SELECT VERSION()` (contains `MariaDB` -> `mariadb`, else `mysql`).
3. `@name` is rewritten to `?` by a lexer that skips single-quoted strings (with `''` and backslash escapes), double-quoted strings, backtick identifiers, `-- ` and `#` line comments and `/* */` block comments, and leaves `@@var` untouched. Values go to the driver as a positional list (server-side prepared statement; the driver's own `:name` handling and its text-substitution fallback are never used). Repeated names bind the same value; a name missing from `named` -> `ArgumentError`. With `positional`, SQL is passed unchanged. No params -> plain text query.
4. Values: inbound `DateTime` -> `toUtc()`, `bool` -> 1/0. Outbound (same result for text and binary protocol): `DATETIME`/`TIMESTAMP`/`DATE` -> `DateTime.utc` built from the returned components; `TINYINT(1)` -> `bool`; binary/blob -> `Uint8List`; integers -> `int`; floats -> `double`; `DECIMAL`, `JSON` and others pass through as the driver returns them (documented). `affectedRows` filled (MySQL counts changed rows, documented); `lastInsertId` = driver `lastInsertID` as `int`, `null` when 0.
5. Errno mapping: 1062/1586 unique, 1048/1364 notNull, 1451/1452 foreignKey, 3819/4025 check -> `ConstraintViolationException` (message = kind + code only; MySQL messages contain the duplicated value); 1213 deadlock and 1205 lock wait timeout -> `TransactionException(retryable: true)`; 1040, 1044, 1045, 1049, 1053, 1927, 2006, 2013, 4031 -> `ConnectionException`; `SocketException`, `TimeoutException`, and any driver client error when the session is no longer connected -> `ConnectionException`; 1064, 1146, 1054 -> `QueryException` with driver message; everything else -> `QueryException('Query failed [errno]')`. `code` = errno as string, `cause` = driver error.
6. Transactions: `beginSql` is `START TRANSACTION`; savepoints work. After a 1213 inside a transaction (server already rolled the whole transaction back), COMMIT throws `TransactionException(retryable: true)` instead of silently committing nothing; the flag resets at the next BEGIN.
7. Capabilities: dialect `mysql`|`mariadb`, `questionMark`, transactionalDdl false, savepoints true, lastInsertId true, concurrentWriters true, returning per OQ1. DDL inside a transaction commits implicitly (documented, asserted by conformance).
8. Pool: `MysqlPool implements DatabaseConnection` over driver `MySQLConnectionPool` (`withConnection`, retry left at the driver default of 1 attempt). `execute` and `transaction` run concurrently on pooled sessions; each transaction runs on a private `MysqlSession` subclass whose `closeSession` is a no-op. `close()` idempotent, waits for in-flight work, then `execute` throws `ConnectionException`; `close()` inside a pool transaction throws `TransactionException` (PG behavior). With `maxConnections: 1`, calling the pool from inside its own transaction action throws `TransactionException` (the driver queue has no acquire timeout, so it would hang).
9. Lifecycle tests: (a) no leftover server threads of the test user after many committed, rolled-back and failing transactions and `close()` (`information_schema.PROCESSLIST`, excluding the admin session's `CONNECTION_ID()`); (b) `close()` while a statement runs (`SELECT SLEEP(1)`) lets it finish; (c) a session killed with `KILL <id>` surfaces `ConnectionException` on the next call; (d) pool still serves `maxConnections` transactions after failing ones.
10. README: usage, URL/sslMode, pool vs single, capabilities, type mapping, errors and message policy, `@name` rewrite rules (string/comment aware; `@identifier` outside literals is a parameter when `named` is given), support matrix (tested: MySQL 8.4, MariaDB 11.8; anything else untested), driver choice and fallback, local Docker commands for both servers.

DB-005 SQLite
11. `SqliteConnection.open(String path, {Duration busyTimeout = const Duration(seconds: 5)})` (file created if missing) and `SqliteConnection.inMemory()`. Both async for API symmetry. After open: `PRAGMA foreign_keys = ON`, `PRAGMA busy_timeout`. Cannot open (bad directory, not a database) -> `ConnectionException`. File-backed data persists across close/reopen.
12. Connection model: one `sqlite3` `Database` per `SqliteConnection extends TransactionalConnection`; no pool. Statements serialize through core. `beginSql` is `BEGIN IMMEDIATE` (takes the write lock up front so `busy_timeout` applies at BEGIN, not mid-transaction). Calls are synchronous FFI and block the isolate (documented).
13. Silent rollback: at COMMIT, if `Database.autocommit` is already true, throw `TransactionException('transaction rolled back by an earlier error')`.
14. Values: inbound `bool` -> 1/0, `DateTime` -> `toUtc().toIso8601String()`; `named` keys bound as `@name` natively (no rewrite). Outbound values are what SQLite stores (no type info is available; see OQ2), `Uint8List` for blobs. `affectedRows` is 0 for read-only statements (`isReadOnly`) and for statements that changed nothing (DDL; detected by `total_changes()` delta), otherwise `updatedRows`. `lastInsertId` is `lastInsertRowId` only when the statement changed rows, else `null`.
15. Extended-code mapping: 2067/1555 unique, 1299 notNull, 787 foreignKey, 275 check, other primary 19 -> unknown (message = kind + code); primary 5 BUSY / 6 LOCKED -> `TransactionException(retryable: true)`; primary 14 CANTOPEN, 26 NOTADB, 11 CORRUPT, 10 IOERR -> `ConnectionException`; primary 1 (syntax, no such table/column) -> `QueryException` with driver message; else `QueryException('Query failed [code]')`. `code` = extended code as string.
16. Capabilities: dialect `sqlite`, `questionMark`, transactionalDdl, returning, savepoints, lastInsertId true; concurrentWriters false.
17. README: usage (file, in-memory), connection model and single writer, `BEGIN IMMEDIATE`, busy timeout, type mapping (bool and timestamp read-back), errors, build note: `sqlite3` uses build hooks, so ship with `dart build cli` (exe + bundled library), not `dart compile exe` (ADR-009, DX-004).

DB-009 conformance
18. `runConformanceSuite({required String name, required DatabaseCapabilities capabilities, required Future<DatabaseConnection> Function() open})` registers the scenario groups. Every adapter runs every scenario; capability differences are expectations parameterized by the capability (for example table exists after DDL rollback iff `!transactionalDdl`), not skipped tests, so the suite also verifies each capability claim.
19. Scenarios: binding (`named`, `positional` with `capabilities.positionalPlaceholder`, both -> `ArgumentError`), type round-trip (null, int, double, String, Uint8List, DateTime UTC, bool per OQ2 table), RETURNING / lastInsertId per capability, commit, rollback, savepoint rollback, DDL rollback per `transactionalDdl`, constraint kinds unique/notNull/foreignKey/check with no bound value in `message`, syntax error -> `QueryException`, `close()` idempotent and `execute` after close -> `ConnectionException`. Each test uses its own random-suffixed table names.
20. Runs: SQLite in-memory and file always; PostgreSQL, MySQL, MariaDB when their URL env var is set; the run fails when `FROGKIT_REQUIRE_<DB>=true` and the URL is unset.

CI and general
21. CI green: format, analyze, unit tests for all new packages in the matrix; `mysql_integration` (both legs) and `postgres_integration` run adapter integration tests plus conformance; 100% line coverage of `lib/` per adapter (see CI design).
22. Each new package: README, CHANGELOG, LICENSE (copy core), `analysis_options.yaml`, version `0.1.0-dev.1`; direct dependency licenses checked and named in the README. Docs in en-US spelling; new words added to `.github/cspell.json`.

## Technical design

### Package layout (mirror `frogkit_db_postgres`)
`frogkit_db_mysql/` (deps: `frogkit_db_core`, `mysql_dart: ^4.0.1`; dev: `test`; `environment.sdk` = driver minimum `^3.6.0`):
- Pure (100% unit-tested): `lib/src/mysql_config.dart` (`MysqlConfig.parse(String url, {int maxConnections = 5})`: host, port, database, user, password, sslMode, maxConnections; never echoes the password), `lib/src/placeholder_rewriter.dart` (`(String, List<Object?>) rewriteNamed(String sql, Map<String, Object?> named)`), `lib/src/error_mapper.dart` (`DatabaseException mapErrno({required int errno, required String message, Object? cause})`; `DatabaseException mapMysqlError(Object error, {bool sessionOpen = true})`), `lib/src/value_mapper.dart` (`prepareParam`, per-column `normalizeValue`, `toQueryResult(IResultSet)`; the column-type decision is a pure function so it is unit-testable).
- Glue (integration-covered): `lib/src/session_executor.dart` (`mysqlCapabilities(String dialect)`, `runStatement(conn, sql, positional, named)`, `abstract class MysqlSession extends TransactionalConnection` with the 1213 flag and COMMIT guard), `lib/src/mysql_connection.dart`, `lib/src/mysql_pool.dart`.
- Barrel exports `MysqlConnection`, `MysqlPool`, `MysqlConfig` only.

`frogkit_db_sqlite/` (deps: `frogkit_db_core`, `sqlite3: ^3.9.2`; dev: `test`; `environment.sdk: ^3.10.0`, the driver minimum; note: this raises the effective SDK floor of the whole workspace resolution to 3.10, which CI already exceeds):
- `lib/src/error_mapper.dart` (`mapSqliteError(Object error)`), `lib/src/value_mapper.dart` (`prepareParam`, result conversion, affectedRows/lastInsertId rule), `lib/src/sqlite_connection.dart`. All covered by tests against real SQLite (in-memory and temp files), so 100% in the matrix job.
- Barrel exports `SqliteConnection`.

`frogkit_db_conformance/` (`publish_to: none`; deps: `frogkit_db_core`, `test`; dev: the three adapters):
- `lib/frogkit_db_conformance.dart` + `lib/src/scenarios.dart`: `runConformanceSuite` (AC 18-19), plus a small per-dialect expectation table for bool/DateTime read-back (OQ2).
- `test/sqlite_conformance_test.dart` (in-memory + temp file), `test/postgres_conformance_test.dart` (`FROGKIT_TEST_POSTGRES_URL`, `FROGKIT_REQUIRE_POSTGRES`), `test/mysql_conformance_test.dart` (`FROGKIT_TEST_MYSQL_URL`, `FROGKIT_REQUIRE_MYSQL`; runs for whichever server the URL points to). Each starts with the "URL is set when required" test (PG pattern).
- Decision: a separate dev-only package that depends on all adapters (not adapters depending on it, not a core test helper). Reason: no dev-dependency cycles, adapters stay free of test-only deps, core stays driver-free, and the matrix job reaches 100% of the suite through SQLite alone.

### Pool decision (MySQL)
Use the driver's `MySQLConnectionPool`: it already provides `withConnection`, health checks, `timeZone`, TLS options and `maxConnections`. Adapter adds only in-flight tracking for graceful `close()` (driver `close()` does not wait), acquisition-vs-callback error separation, and the `maxConnections: 1` self-call guard. Copy the structure of `postgres_pool.dart`.

### MySQL session details
- Silent rollback: MySQL exposes no in-transaction status through `mysql_dart`, so `MysqlSession.executeOnSession` tracks it: set flag when a 1213 is mapped while in a transaction, throw at `commitSql`, clear at `beginSql`.
- The driver's `transactional()` is never used; core orchestrates.
- A DDL statement inside a transaction implicitly commits and drops savepoints; a later `RELEASE SAVEPOINT` fails with 1305 -> `QueryException`. Documented, not worked around.

### Tests (2-4 per feature, no others)
MySQL (`packages/frogkit_db_mysql/test/`):
1. `placeholder_rewriter_test.dart`: literals with escaped quotes, double quotes, backticks, all three comment forms, `@@var`, repeated name, missing name -> `ArgumentError`.
2. `error_mapper_test.dart` + `mysql_config_test.dart`: errno table incl. connection codes and `sessionOpen: false`; message never contains a supplied value; URL defaults, schemes, sslMode, percent-decoding, bad URL hides the password; column normalization function.
3. `integration/mysql_integration_test.dart` (helper `integration/support.dart`, `FROGKIT_TEST_MYSQL_URL`, optional `FROGKIT_TEST_MYSQL_DIALECT` asserted against detection): binding/types/UTC with a non-UTC client value, TLS session check (`SHOW STATUS LIKE 'Ssl_cipher'` non-empty with `require`), transactions/savepoints/implicit DDL commit, real 1062/1048/1452/3819-or-4025/1064, real deadlock between two sessions -> retryable, COMMIT after deadlock throws, wrong port/password -> `ConnectionException`.
4. Same file, `lifecycle` group: AC 9 (a)-(d) for connection and pool, pool concurrency with `SLEEP`.

SQLite (`packages/frogkit_db_sqlite/test/`):
1. `error_mapper_test.dart`: extended-code table, message policy.
2. `value_mapper_test.dart`: inbound normalization, affectedRows/lastInsertId rule.
3. `sqlite_connection_test.dart`: in-memory and file: CRUD, `@name`/`?`, RETURNING, transactions, savepoints, DDL rollback, silent-rollback guard at COMMIT, persistence after reopen, open failure -> `ConnectionException`, second connection on the same file with short busy timeout -> retryable `TransactionException`, close idempotent.

Conformance: the scenario groups of AC 19 (binding+types, transactions+DDL, errors, lifecycle) are the tests.

### CI (`.github/workflows/frogkit_packages.yaml`)
- `build` matrix: discovers the three new packages automatically. Switch from nominal `min_coverage` to the reusable workflow's `coverage_excludes` input, chosen per package by an expression on `matrix.package`: postgres excludes `**/postgres_connection.dart **/postgres_pool.dart **/session_executor.dart`, mysql excludes `**/mysql_connection.dart **/mysql_pool.dart **/session_executor.dart`; `min_coverage` back to 100 for all. Developer first confirms the input name and glob format in `very_good_workflows` `dart_package.yml@v2`; if it fails on the first CI run, fall back to the current nominal `min_coverage: 1` for postgres and mysql with the existing comment. SQLite and conformance stay at 100 with no excludes.
- New `mysql_integration` job (copy `postgres_integration`): `strategy.matrix.include` with `{name: mysql, image: mysql:8.4, health: "mysqladmin ping -h 127.0.0.1 --silent"}` and `{name: mariadb, image: mariadb:11.8, health: "healthcheck.sh --connect --innodb_initialized"}`; `services.db.image` from the matrix; `MYSQL_DATABASE=frogkit_test`, `MYSQL_USER=frogkit`, `MYSQL_PASSWORD` and `MYSQL_ROOT_PASSWORD` derived per run from `github.run_id`/`run_attempt` (distinct prefixes, no literals); job env `FROGKIT_TEST_MYSQL_URL` (`127.0.0.1:3306`, `sslMode=require`), `FROGKIT_REQUIRE_MYSQL: "true"`, `FROGKIT_TEST_MYSQL_DIALECT` from `matrix.name`. Steps: pinned checkout (`persist-credentials: false`), pinned setup-dart, `dart pub get`, adapter tests with coverage + the same 100% lcov gate (each leg; dialect-specific code written so both legs cover it), then `dart test` in `packages/frogkit_db_conformance`. Job `permissions: contents: read`. Values reach `run:` only through `env`, never inline `${{ }}`.
- `postgres_integration`: add a final step `dart test` in `packages/frogkit_db_conformance` (job env already has URL and require flag).
- Path filters already cover `packages/frogkit_*/**`.

### Order and parallelism
- Wave 0 (one developer, short): scaffold all three packages (`pubspec.yaml`, `analysis_options.yaml`, `LICENSE`, `CHANGELOG.md`, empty barrel) and add them to root `/pubspec.yaml` workspace list; `dart pub get` passes. Needed first because a workspace entry without a directory breaks `pub get` for everyone.
- Wave 1 (parallel, disjoint):
  - Dev A: `packages/frogkit_db_mysql/lib/src/{mysql_config,placeholder_rewriter,error_mapper,value_mapper}.dart`, `test/*_test.dart`, barrel (pure exports).
  - Dev B: all of `packages/frogkit_db_sqlite/**` (lib, tests, README, pubspec deps).
  - Dev C: `.github/workflows/frogkit_packages.yaml`, `.github/cspell.json`.
- Wave 2 (parallel, after Wave 1):
  - Dev A: `packages/frogkit_db_mysql/lib/src/{session_executor,mysql_connection,mysql_pool}.dart`, `test/integration/**`, `README.md`, barrel glue exports.
  - Dev D: all of `packages/frogkit_db_conformance/**` (codes against the fixed MySQL API from this spec; runs SQLite and PG locally, MySQL once Dev A lands).
- Then verifier (format, analyze, unit tests, integration and conformance against local PG, MySQL 8.4 and MariaDB containers, coverage), reviewer (one per area if large: mysql, sqlite, conformance+CI). QA not applicable (no UI).

### Owner-only items
Pub name check for `frogkit_db_mysql` and `frogkit_db_sqlite` (`platform/tool/check_pub_names.sh`); add both `mysql_integration` legs to branch-protection required checks; ADR-009 is still "Proposed" (accept or note); DX-004 decision on `dart build cli` vs `dart compile exe`; no publishing.

## Open questions
1. MariaDB `returning`: core defines it as INSERT/UPDATE/DELETE ... RETURNING; MariaDB has INSERT/DELETE RETURNING but no UPDATE RETURNING. Recommend `returning: false` for both MySQL and MariaDB, README notes the partial MariaDB support.
2. Bool and DateTime read-back on SQLite: the driver gives no column types, so the adapter cannot normalize outbound values. Recommend no guessing: SQLite returns `int` 0/1 and ISO-8601 `String`, documented as a dialect difference; conformance asserts a per-dialect expectation table; MySQL maps `TINYINT(1)` to `bool` and `DATETIME`/`TIMESTAMP` to UTC `DateTime`. Alternative (rejected for S3): a core capability or typed-read helper (core change).
3. Conformance location: recommend the dev-only package `packages/frogkit_db_conformance` that depends on all adapters (as designed), not a core test helper and not a dev dependency of each adapter.
4. Matrix coverage: recommend `coverage_excludes` for glue files with `min_coverage: 100` (also for postgres), falling back to nominal `min_coverage: 1` if the input does not work on the first CI run.
5. MySQL CI TLS: recommend both legs run with `sslMode=require` (both images create certificates on first start), which tests the TLS default; if one image has no TLS, use `sslMode=disable` for that leg only and say so in the workflow comment and README.

## Şef decisions (2026-12-05)
- OQ1–OQ5: recommended defaults accepted.
- All new docs en-US spelling; add new technical terms to `.github/cspell.json`.
