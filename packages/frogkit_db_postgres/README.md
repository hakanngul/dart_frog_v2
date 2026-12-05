# frogkit_db_postgres

PostgreSQL adapter for the FrogKit database SPI (`frogkit_db_core`), built on
[`package:postgres`](https://pub.dev/packages/postgres) 3.x. It offers a
single-session `PostgresConnection` and a thin `PostgresPool`.

## Usage

```dart
import 'package:frogkit_db_postgres/frogkit_db_postgres.dart';

final db = await PostgresPool.open(
  'postgres://user:pass@localhost:5432/app?sslMode=require',
  maxConnections: 5,
);

await db.execute(
  'INSERT INTO items (name) VALUES (@name)',
  named: {'name': 'a'},
);
final r = await db.execute(
  'SELECT id FROM items WHERE name = \$1',
  positional: ['a'],
);
await db.transaction((tx) async {
  await tx.execute('UPDATE items SET name = @n', named: {'n': 'b'});
  await tx.savepoint((sp) => sp.execute('DELETE FROM items'));
});
await db.close();
```

## URL format

`postgres://user:pass@host:port/db?sslMode=disable|require|verifyFull`

- User and password are percent-decoded. The port defaults to 5432.
- **`sslMode` defaults to `require`** (TLS on). `require` encrypts but does not
  verify the server certificate; use `verifyFull` in production. Local or CI
  servers without TLS need `?sslMode=disable`.
- The session time zone is forced to UTC. `application_name` defaults to
  `frogkit` (the `applicationName` argument of `open` changes it).
- An invalid URL throws `ArgumentError` (the message never contains the
  password). Bad host, port or credentials throw `ConnectionException`.

## Pool vs single connection

- `PostgresConnection.open(url)`: one session; statements and transactions run
  one at a time. Use it for scripts, tests and migrations.
- `PostgresPool.open(url, {maxConnections})`: `execute` and `transaction` run
  concurrently on pooled sessions; a transaction stays on one session.
  `open` checks that the server is reachable.
- `close()` is idempotent, waits for work in flight, then closes all sessions.
  Later calls throw `ConnectionException`. If `close()` fails, the error is
  rethrown, the pool stays closed (new work throws `ConnectionException`) and
  `close()` may be retried.
- Using the pool instead of the `tx` inside a transaction of a pool with
  `maxConnections: 1` waits for the driver's connect timeout and then throws
  `ConnectionException`; always use the `tx` inside the action.
- `PostgresPool.transaction` runs on one pooled session. If the action swallows
  a database error, COMMIT would silently roll back in PostgreSQL; the adapter
  detects this and throws a non-retryable `TransactionException`.

Never issue `BEGIN`, `COMMIT` or `ROLLBACK` through `execute` or `tx.execute`;
use `transaction` and `tx.savepoint`. Calling `close()` from inside a
transaction action throws `TransactionException`.

## Capabilities

Dialect `postgres`, positional placeholder `$1..$n`, transactional DDL,
`RETURNING`, savepoints and concurrent writers are supported. `lastInsertId`
is not: `QueryResult.lastInsertId` is always `null`, use `RETURNING`.
`affectedRows` is filled.

## Type mapping

Values you bind and values you read are `null`, `bool`, `int`, `double`,
`String`, `Uint8List` and `DateTime`. `DateTime` is always converted to UTC
(on binding and on reading). Every other driver type passes through unchanged:
`numeric`, `json`/`jsonb` (returned as the driver decodes them), arrays,
ranges, intervals and so on. Normalize them in your code if you need to.

## Errors

SQLSTATE decides the exception. `code` is the SQLSTATE for server errors and
`null` for socket and driver errors; `cause` is the driver error (it may
contain raw driver text, do not log it). A pool acquire timeout, socket errors
and fatal or closed-connection driver errors are `ConnectionException`; other
driver errors (for example "Could not infer type of value") are
`QueryException`.

| SQLSTATE | Exception |
|---|---|
| 23505, 23502, 23503, 23514 (other 23xxx: `unknown`) | `ConstraintViolationException` |
| 40001, 40P01 | `TransactionException(retryable: true)` |
| 08xxx, 28xxx, 57P01, 57P03, socket and driver connection errors | `ConnectionException` |
| everything else | `QueryException` |

Error-message policy: `message` never contains bound values. Constraint
violations report the kind and constraint name only; syntax-class (42) and
connection/login-class (08, 28) errors use the driver message (it may contain
user or host names); every other
class gets a generic text plus the code. The driver's `detail` is never used.

## Running the integration tests locally

Integration tests skip when `FROGKIT_TEST_POSTGRES_URL` is unset (and fail
when `FROGKIT_REQUIRE_POSTGRES=true` and it is unset; CI sets that flag).

```sh
docker run -d --name frogkit-pg -p 55432:5432 \
  -e POSTGRES_USER=frogkit -e POSTGRES_PASSWORD=frogkit \
  -e POSTGRES_DB=frogkit_test postgres:17-alpine

FROGKIT_TEST_POSTGRES_URL='postgres://frogkit:frogkit@localhost:55432/frogkit_test?sslMode=disable' \
  dart test
```
