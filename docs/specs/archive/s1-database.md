# S1 — Database SPI & ORM feasibility (DB-001, DB-002)

Sources: `platform/planning/{BACKLOG.csv,SPRINT_PLAN.md,DEFINITION_OF_DONE.md}`, `platform/docs/{ARCHITECTURE,PACKAGING}.md`, ADR-001/002/003, `platform/docs/research/DB-001-candidates.md`, `.github/workflows/frogkit_packages.yaml`.
Environment: Dart 3.14.2; Docker with `postgres:17-alpine`, `mariadb:11`, `mysql:8.4`; pub.dev reachable.
Language: code, identifiers and this spec in English; `platform/docs/**` documents (results, ADR) in Turkish with English file names (ADR README rule).

## Requirements

### DB-001 — Driver & ORM spike
Scope: compare two approaches with the same scenarios on PostgreSQL, SQLite, MariaDB and MySQL; publish results, a capability matrix and ADR-009.

- **(A) Thin own SPI over raw drivers**: `postgres` (v3), `sqlite3`, `mysql_dart`.
  - `mysql_dart` over `mysql1`/`mysql_client_plus`: broadest stated matrix (MariaDB 10.11/11.8, MySQL 5.5–9.7), `caching_sha2_password` (default auth in `mysql:8.4`), binary-protocol prepared statements, active. If it fails a scenario that the driver should support, retry that scenario with `mysql_client_plus` (timebox 2 h) and record both.
- **(B) Existing multi-DB ORM**: `ormed` (+ `ormed_postgres`, `ormed_mysql`, `ormed_sqlite`).
  - Chosen over `dox_orm`: it sits on the same pure-Dart drivers as (A) (`postgres`, `mysql_client_plus`, `sqlite3`), so the comparison isolates the ORM layer; its driver-interface design matches ADR-002; Dox 3.x depends on new Rust-native drivers (toolchain/AOT/binary distribution risk) and was just rewritten. Over `angel3_orm`: tied to the Angel3 framework, SQLite support unclear. If ormed needs codegen, use its documented minimal path and record the cost.

Scenarios (identical for A and B, run on every DB):
- **S1 DDL**: create table `items` (auto-increment PK, `name` text NOT NULL UNIQUE, `qty` int, `price` double, `active` bool, `created_at` timestamp, `payload` bytes nullable). Dialect-specific DDL allowed in A; schema/migration API in B.
- **S2 CRUD**: insert 3 rows and obtain generated ids (RETURNING or last-insert-id), select by id, update, delete, count.
- **S3 Binding**: positional and named parameters; round-trip null, int, double, string with quotes and non-ASCII, bool, UTC `DateTime`, bytes; the string `'; DROP TABLE items; --` is stored literally.
- **S4 Transaction**: commit is visible; an exception inside the block rolls back; a nested savepoint rolls back only the inner part.
- **S5 Migration/DDL in transaction**: create a table inside a transaction, roll back, record whether the table still exists. In B also run one migration up and down.
- **S6 Error mapping**: unique violation, NOT NULL violation, syntax error, connection refused (wrong port). Record which code is available (SQLSTATE, MySQL errno, SQLite extended result code) and how it maps to the DB-002 exception types.
- Also record per approach: scenario lines of code, direct + transitive dependency count (`dart pub deps`), whether `dart compile exe` builds and runs the scenarios.

Acceptance criteria:
1. A and B each implement S1–S6 as a test suite that runs on PostgreSQL and SQLite; MariaDB and MySQL are run too; a DB whose scenario cannot run is recorded with the reason, not hidden.
2. Spike code lives in `platform/spikes/db-001/`, is not a workspace member, and runs from its README with one script that starts the Docker DBs.
3. `platform/docs/research/DB-001-spike-results.md` contains: a scenario × approach × DB pass/fail table, the capability matrix (PG / MariaDB / MySQL / SQLite: transactional DDL, RETURNING, savepoints, last-insert-id, named parameters native, error code source, concurrent writers), the measurements above, and scoring against the decision criteria.
4. `platform/docs/adr/ADR-009-database-drivers-and-orm.md` (Status: Proposed) records the driver per DB and the build-vs-reuse ORM decision with the evidence link; ADR README table lists ADR-009; ADR-003 status reads "Proposed — superseded by ADR-009 once accepted"; ADR-002's driver-choice open question points to ADR-009.
5. Every SQL in spike code uses parameter binding for values (DoD Database).

Decision criteria (used in the results doc and ADR-009):
- Must: all S1–S6 pass on PostgreSQL and SQLite and on at least one of MariaDB/MySQL; license MIT/BSD; release within the last 6 months; `dart compile exe` works.
- Must for reuse (B): the ORM can run over `frogkit_db_core` connections, or its driver layer can be adapted without forking, so that frogkit adapters remain the only connection owners (ADR-002).
- Weighted: error information sufficient for the exception mapping; transitive dependencies; API stability (pre-1.0, bus factor); scenario LOC.
- Build-vs-reuse threshold (answers ADR-003's open question): reuse the ORM only if it meets all must criteria; otherwise build a thin own ORM (DB-007) on `frogkit_db_core` and say which ORM design ideas are borrowed.

### DB-002 — `packages/frogkit_db_core`
Scope: pure-Dart SPI for connection, transaction, query with parameter binding, row/result, exception hierarchy and capabilities. No driver dependency, no pool type, no SQL generation.

Acceptance criteria:
6. Package `packages/frogkit_db_core` exists per the PACKAGING new-package checklist (version `0.1.0-dev.1`, `resolution: workspace`, README, CHANGELOG, LICENSE, `analysis_options.yaml`) and is listed in the root `pubspec.yaml` workspace.
7. Its only runtime dependency is the Dart SDK; `dev_dependencies` is `test` only.
8. Public API is exactly the types in the Technical design, each with dartdoc (`public_member_api_docs` lint).
9. `dart format`, `dart analyze --fatal-infos` and `dart test --coverage` pass with 100% line coverage, i.e. the package passes `frogkit_packages.yaml` unchanged.
10. Tests T1–T4 (Technical design) exist; no other tests.
11. README states the transaction semantics, the parameter rules, and that capability differences are reported, not hidden.

### Out of scope
- Adapter packages `frogkit_db_postgres/mysql/sqlite` (DB-003..005), pooling, conformance suite (DB-009), migrations (DB-006), ORM/query builder (DB-007/008).
- CI for spike code; GitHub service containers (come with DB-003).
- Performance benchmarking beyond the noted measurements.

### Needs the owner
- Accepting/rejecting ADR-009 (and the ADR-002/003 Review records).
- Confirming `frogkit_packages.yaml` runs green on GitHub for the first PR containing `frogkit_db_core`.

## Technical design

### DB-001 spike layout
`platform/spikes/db-001/`:
- `README.md`: how to run; DB ports and env vars.
- `tool/db_up.sh` / `tool/db_down.sh`: `docker run -d` the three images with fixed names and ports — PostgreSQL `55432`, MariaDB `53306`, MySQL `53307`; user/password/database `spike`/`spike`/`spike`; wait until ready. SQLite uses a temp file and `:memory:`.
- `raw_spi/` (approach A, standalone Dart package): `lib/spi.dart` (draft of the DB-002 interfaces, local copy), `lib/postgres_adapter.dart`, `lib/sqlite_adapter.dart`, `lib/mysql_adapter.dart`, `test/scenarios_test.dart` (S1–S6 in a group per DB).
- `orm_ormed/` (approach B, standalone Dart package): `test/scenarios_test.dart` plus whatever model/migration files ormed requires.
- Each DB group skips with a message when its env var (`SPIKE_PG_URL`, `SPIKE_MARIADB_URL`, `SPIKE_MYSQL_URL`) is missing; run with `dart test` inside each package.
- Not in the root workspace (no `resolution: workspace`); `pubspec.lock` committed for reproducibility. `platform/**` is already excluded from cspell and from the frogkit CI. If pub refuses a nested non-member package, report it rather than adding it to the workspace.
- Spike code is throwaway: no lint/coverage bar beyond `dart analyze` without errors.

### DB-002 package `packages/frogkit_db_core`
Files:
- `pubspec.yaml`: `name: frogkit_db_core`, `version: 0.1.0-dev.1`, `resolution: workspace`, `environment.sdk: ^3.5.0` (same as root), `dev_dependencies: test`.
- `analysis_options.yaml`: `include: ../../analysis_options.yaml` (as `dart_frog_cli`).
- `README.md`, `CHANGELOG.md` (`# 0.1.0-dev.1`), `LICENSE` (copy of the repo's MIT license).
- `lib/frogkit_db_core.dart`: exports the `src` files below only.
- `lib/src/query_executor.dart`
  - `abstract interface class QueryExecutor`
    - `Future<QueryResult> execute(String sql, {List<Object?> positional = const [], Map<String, Object?> named = const {}})` — at most one of the two may be non-empty; values are always bound, never interpolated. Supported value types: `null`, `bool`, `int`, `double`, `String`, `DateTime` (UTC), `Uint8List`; adapters may accept more.
- `lib/src/database_connection.dart`
  - `abstract interface class DatabaseConnection implements QueryExecutor`
    - `DatabaseCapabilities get capabilities`
    - `Future<T> transaction<T>(Future<T> Function(Transaction tx) action)` — commits when `action` completes, rolls back and rethrows when it throws.
    - `Future<void> close()` — idempotent; `execute` after close throws `ConnectionException`.
    - `bool get isClosed`
    - A connection may be backed by a single driver connection or a driver pool; the adapter decides.
  - `abstract interface class Transaction implements QueryExecutor`
    - `Future<T> savepoint<T>(Future<T> Function(Transaction tx) action)` — same commit/rollback rule; throws `UnsupportedFeatureException` when `capabilities.savepoints` is false.
- `lib/src/query_result.dart`
  - `final class Row` — `Row(List<String> columns, List<Object?> values)`; `List<String> get columns`; `Object? operator [](String column)` (unknown column → `ArgumentError`); `Object? valueAt(int index)`; `T get<T>(String column)` (plain cast); `Map<String, Object?> toMap()`.
  - `final class QueryResult` — `QueryResult({required List<String> columns, required List<Row> rows, int affectedRows = 0, Object? lastInsertId})`; getters for each; `bool get isEmpty`.
- `lib/src/capabilities.dart`
  - `enum PositionalPlaceholder { questionMark, dollarNumbered }`
  - `final class DatabaseCapabilities` — const constructor, all named: `required String dialect` (e.g. `postgres`, `mysql`, `mariadb`, `sqlite`), `required PositionalPlaceholder positionalPlaceholder`, and bools defaulting to `false`: `transactionalDdl`, `returning`, `savepoints`, `lastInsertId`, `concurrentWriters`. No other members.
- `lib/src/exceptions.dart`
  - `class DatabaseException implements Exception` — `message`, `String? code` (SQLSTATE / errno / SQLite code), `Object? cause`; `toString()` includes type, message and code, never SQL parameter values.
  - Subclasses: `ConnectionException`, `QueryException`, `ConstraintViolationException` (adds `ConstraintKind kind`), `TransactionException` (adds `bool retryable` for deadlock/serialization failures), `UnsupportedFeatureException`.
  - `enum ConstraintKind { unique, foreignKey, notNull, check, unknown }`
- The spike-A draft (`raw_spi/lib/spi.dart`) may refine names or add a flag; any change from this list is noted in the developer's report and in ADR-009. No fake adapter: `lib/` has no logic that needs one.

Tests (no other tests):
- T1 `test/src/row_test.dart`: reads values by column name and index; unknown column throws `ArgumentError`; `toMap` preserves column order.
- T2 `test/src/query_result_test.dart`: exposes columns, rows, `affectedRows`, `lastInsertId`; `isEmpty` for no rows.
- T3 `test/src/exceptions_test.dart`: every subclass is a `DatabaseException`; `kind` and `retryable` are kept; `toString` contains message and code.
- T4 `test/src/capabilities_test.dart`: defaults are `false`; given flags and dialect are exposed.

### Order of work and parallelism
| Step | Developer | Files (disjoint) | Depends on |
|---|---|---|---|
| 1a | dev-A | `platform/spikes/db-001/README.md`, `tool/**`, `raw_spi/**` | — |
| 1b | dev-B | `platform/spikes/db-001/orm_ormed/**` (+ `dox_smoke/**` if OQ2 = yes) | — (uses the ports above; starts DBs with the commands in the spec until `tool/` exists) |
| 2a | dev-C | `platform/docs/research/DB-001-spike-results.md`, `platform/docs/adr/ADR-009-database-drivers-and-orm.md`, `platform/docs/adr/ADR-003-orm-evaluate-before-build.md` (status line), `platform/docs/adr/ADR-002-database-spi-adapters.md` (one open-question line), `platform/docs/adr/README.md` (table row) | 1a + 1b reports |
| 2b | dev-D | `packages/frogkit_db_core/**`, root `pubspec.yaml` | 1a (`raw_spi/lib/spi.dart`) |

1a ∥ 1b; then 2a ∥ 2b. Verification: spike suites against Docker (verifier reports per-DB pass/fail); for 2b, the `frogkit_packages.yaml` steps locally in `packages/frogkit_db_core` (format, analyze, test with coverage 100%).

## Open questions
1. Parameter syntax across DBs. Recommended: named parameters use `@name` as the portable form (native in `postgres` v3 `Sql.named` and SQLite; the MySQL adapter rewrites it); positional parameters use the adapter's native placeholder, exposed as `capabilities.positionalPlaceholder`. No SQL rewriting in core.
2. Dox, which ADR-003 names explicitly. Recommended: a 2 h timeboxed smoke check in `platform/spikes/db-001/dox_smoke/` (install, `dart compile exe`, S2 on PostgreSQL only), recorded in the results doc; no full scenario suite.
3. Pool abstraction in core. Recommended: none in S1; `DatabaseConnection` may be pool-backed; pool config stays in each adapter (ARCHITECTURE: no PostgreSQL pool assumptions for SQLite).
4. ADR-003 status. Recommended: ADR-009 is `Proposed`; ADR-003 is marked "superseded by ADR-009 once accepted"; the owner flips both when filling the Review records.
5. Keeping spike code. Recommended: commit it under `platform/spikes/db-001/` as evidence, outside CI; delete it when DB-005 is merged.

## Şef decisions (2026-12-05)
- OQ1, OQ3, OQ4, OQ5: recommended defaults accepted.
- OQ2: **no** Dox smoke check. Reason recorded in ADR-009: Dox 3.x depends on new Rust-native drivers (toolchain/AOT/distribution risk) and was just rewritten; it fails the maturity criterion without a spike.
