# frogkit_db_mysql

MySQL and MariaDB adapter for the FrogKit database SPI (`frogkit_db_core`),
built on [`package:mysql_dart`](https://pub.dev/packages/mysql_dart) 4.x
(MIT). It offers a single-session `MysqlConnection` and a thin `MysqlPool`.
Direct dependencies: `frogkit_db_core` (same repository) and `mysql_dart` (MIT).

**Support matrix.** Tested against MySQL 8.4 and MariaDB 11.x (11.8 in CI).
Other versions and servers are untested.

## Usage

```dart
import 'package:frogkit_db_mysql/frogkit_db_mysql.dart';

final db = await MysqlPool.open(
  'mysql://user:pass@localhost:3306/app?sslMode=require',
  maxConnections: 5,
);

await db.execute(
  'INSERT INTO items (name) VALUES (@name)',
  named: {'name': 'a'},
);
final r = await db.execute(
  'SELECT id FROM items WHERE name = ?',
  positional: ['a'],
);
await db.transaction((tx) async {
  await tx.execute('UPDATE items SET name = @n', named: {'n': 'b'});
  await tx.savepoint((sp) => sp.execute('DELETE FROM items'));
});
await db.close();
```

## URL format

`mysql://user:pass@host:port/db?sslMode=disable|require|verifyFull`
(`mariadb://` is accepted too and behaves the same).

- User and password are percent-decoded. The port defaults to 3306.
- **`sslMode` defaults to `require`** (TLS on). `require` encrypts but does
  **not** verify the server certificate, so it protects against passive
  eavesdropping only; use `verifyFull` in production. `disable` is plain TCP
  and the only mode that sets the driver's `allowPublicKeyRetrieval`. Servers
  without TLS need `?sslMode=disable`.
- Every session runs `SET time_zone = '+00:00'` right after connecting. The
  dialect (`mysql` or `mariadb`) is detected once at open from
  `SELECT VERSION()`.
- An invalid URL throws `ArgumentError` (the message never contains the
  password). Bad host, port, credentials or database throw
  `ConnectionException`.

## Pool vs single connection

- `MysqlConnection.open(url)`: one session; statements and transactions run
  one at a time. Use it for scripts, tests and migrations.
- `MysqlPool.open(url, {maxConnections = 5})`: `execute` and `transaction` run
  concurrently on pooled sessions; a transaction stays on one session. `open`
  checks that the server is reachable. Built on the driver's
  `MySQLConnectionPool` (no automatic retry).
- `close()` is idempotent, waits for work in flight, then closes all sessions.
  Later calls throw `ConnectionException`. Calling `close()` from inside a
  transaction action throws `TransactionException`.
- With `maxConnections: 1`, using the pool instead of the `tx` inside a
  transaction throws `TransactionException` (the driver queue has no acquire
  timeout, so it would wait forever). Always use the `tx` inside the action.
- Only failures to acquire a pooled session become `ConnectionException`;
  errors thrown by your callback pass through unchanged. A session whose
  rollback failed is closed and never returns to the pool.

Never issue `START TRANSACTION`, `BEGIN`, `COMMIT`, `ROLLBACK` or
`SAVEPOINT` through `execute` or `tx.execute`; use `transaction` and
`tx.savepoint`. The adapter tracks transaction state from its own control
statements only. Likewise, do not run session-changing SQL (`SET ...`,
`START TRANSACTION`) through `MysqlPool.execute`: the driver does not reset a
connection when it returns to the pool, so the change leaks into later work.

## Parameters: `@name` and `?`

- With `named`, the adapter rewrites `@name` to `?` with its own lexer and
  sends the values as a positional list to a server-side prepared statement.
  The driver's own `:name` handling and text substitution are never used.
- The lexer skips single-quoted strings (with `''` and backslash escapes),
  double-quoted strings, backtick identifiers, `-- ` and `#` line comments and
  `/* */` block comments. `@@system_var` is left untouched. Any other
  `@identifier` outside literals is a parameter when `named` is given, so
  user variables (`@x := 1`) cannot be combined with `named` unless the
  name is passed too. A name followed directly by a non-ASCII character or
  `$` (`@a$b`, `@aü`) throws `ArgumentError`.
- Executable comments (`/*! ... */`, `/*M! ... */`) are skipped like other
  comments. The lexer assumes the default `sql_mode` quoting: servers using
  `NO_BACKSLASH_ESCAPES` or `ANSI_QUOTES` are not supported.
- A repeated name binds the same value each time. A name missing from
  `named` throws `ArgumentError`.
- With `positional`, the SQL (with `?`) is passed unchanged. `positional` and
  `named` together throw `ArgumentError`. Without parameters the statement
  runs as a plain text query.

## Capabilities

Dialect `mysql` or `mariadb`, positional placeholder `?`, savepoints,
`lastInsertId` and concurrent writers are supported. `transactionalDdl` is
false: DDL commits the running transaction implicitly (and drops its
savepoints, so a later `RELEASE SAVEPOINT` fails with a `QueryException`).
`returning` is false for both servers: MariaDB supports
`INSERT ... RETURNING` and `DELETE ... RETURNING` (use them through `execute`
if you accept being MariaDB-only), but not `UPDATE ... RETURNING`, and MySQL
has none.

`affectedRows` is filled; MySQL counts changed rows, not matched rows.
`lastInsertId` is the driver's `lastInsertID` as `int`, `null` when 0.

## Type mapping

Binding: `DateTime` is converted to UTC, `bool` becomes 1 or 0; `null`, `int`,
`double`, `String` and `Uint8List` are bound as they are.

Reading (the same result for text and binary protocol):

| Column | Dart |
|---|---|
| `DATETIME`, `TIMESTAMP`, `DATE` | UTC `DateTime` built from the returned components (zero dates: `null`) |
| `TINYINT(1)` | `bool` |
| `BLOB` family | `Uint8List` (`TEXT` columns use blob type codes; the driver decodes them to `String`) |
| `FLOAT` | `double` rounded to 7 significant digits (the text and binary protocol agree) |
| `BINARY`, `VARBINARY` | read back **lossy** (the driver decodes them as text); store binary data in `BLOB` columns |
| integer types | `int` (`BIGINT UNSIGNED` above 2^63-1: `BigInt`) |
| `DOUBLE` | `double` |
| `DECIMAL`, `JSON`, text, others | as the driver returns them |

A non-zero date the adapter cannot parse throws `FormatException` (only zero
dates become `null`).

## Errors

The MySQL errno decides the exception. `code` is the errno as a string and
`cause` is the driver error (it may contain raw driver text, do not log it).

| Errno | Exception |
|---|---|
| 1062, 1586 unique; 1048, 1364 not null; 1451, 1452 foreign key; 3819, 4025 check | `ConstraintViolationException` |
| 1213 deadlock, 1205 lock wait timeout | `TransactionException(retryable: true)` |
| 1040, 1044, 1045, 1049, 1053, 1158-1161, 1184, 1927, 2006, 2013, 4031; socket, TLS and timeout errors; driver client errors once the session is gone | `ConnectionException` |
| 1064, 1146, 1054 | `QueryException` with the driver message |
| everything else | `QueryException('Query failed [errno]')` |

When the driver session is already gone, every server error except a
constraint violation is a `ConnectionException`.

Error-message policy: the adapter never classifies by message text, and
`message` never contains bound values or driver detail, except for 1064, 1146
and 1054 (syntax, unknown table or column), which use the driver message.
That message can echo the SQL text near the error (inline literals you wrote
into the SQL, never bound values).
After a deadlock (1213) the server has rolled back the whole transaction; if
your action swallows that error, COMMIT throws
`TransactionException(retryable: true)` instead of silently committing nothing. After the deadlock, `ROLLBACK TO` and
`RELEASE SAVEPOINT` are no-ops (the server dropped the savepoints) and every
other statement in that transaction throws the same retryable exception, so
nothing is committed automatically.

## Driver choice

`mysql_dart` 4.x is the driver (ADR-009). `mysql_client_plus` is the documented
fallback and is only considered if `mysql_dart` hits a blocker.

## Running the integration tests locally

Integration tests skip when `FROGKIT_TEST_MYSQL_URL` is unset (and fail when
`FROGKIT_REQUIRE_MYSQL=true` and it is unset; CI sets that flag).
`FROGKIT_TEST_MYSQL_DIALECT` (`mysql` or `mariadb`) is checked against the
detected dialect.

```sh
docker run -d --name frogkit-mysql -p 53307:3306 \
  -e MYSQL_DATABASE=frogkit_test -e MYSQL_USER=frogkit \
  -e MYSQL_PASSWORD=frogkit -e MYSQL_ROOT_PASSWORD=frogkit-root mysql:8.4

docker run -d --name frogkit-mariadb -p 53306:3306 \
  -e MYSQL_DATABASE=frogkit_test -e MYSQL_USER=frogkit \
  -e MYSQL_PASSWORD=frogkit -e MYSQL_ROOT_PASSWORD=frogkit-root mariadb:11.8

FROGKIT_TEST_MYSQL_URL='mysql://frogkit:frogkit@localhost:53307/frogkit_test?sslMode=require' \
FROGKIT_TEST_MYSQL_DIALECT=mysql dart test

FROGKIT_TEST_MYSQL_URL='mariadb://frogkit:frogkit@localhost:53306/frogkit_test?sslMode=require' \
FROGKIT_TEST_MYSQL_DIALECT=mariadb dart test
```

Both images create a TLS certificate on first start, so `sslMode=require`
works; use `sslMode=disable` if your server has no TLS.
