# frogkit_db_sqlite

SQLite adapter for the FrogKit database SPI (`frogkit_db_core`), built on
[`package:sqlite3`](https://pub.dev/packages/sqlite3) 3.x. It offers a
`SqliteConnection` for file-backed and in-memory databases.

Dependency licenses: `frogkit_db_core` (same license as this package) and
`sqlite3` (MIT).

## Usage

```dart
import 'package:frogkit_db_sqlite/frogkit_db_sqlite.dart';

// File-backed (created if missing) ...
final db = await SqliteConnection.open('app.sqlite');
// ... or in-memory (private to this connection, gone on close).
final mem = await SqliteConnection.inMemory();

await db.execute('CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)');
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

Both `open` and `inMemory` are async for API symmetry with the other adapters,
although opening is synchronous underneath.

After opening, the adapter runs `PRAGMA foreign_keys = ON` and
`PRAGMA busy_timeout`. `open(path, {busyTimeout})` defaults to 5 seconds.
A path that cannot be opened (missing directory) or a file that is not a
database throws `ConnectionException`.

## Connection model and single writer

- One `sqlite3` database handle per `SqliteConnection`; there is no pool.
  Statements and transactions are serialized by `frogkit_db_core`.
- SQLite allows one writer at a time (`concurrentWriters` is `false`). Several
  connections to the same file are fine, but writers take turns.
- Transactions start with `BEGIN IMMEDIATE`, which takes the write lock up
  front. A second connection therefore waits (up to `busyTimeout`) at `BEGIN`
  and, when the timeout expires, fails there with a retryable
  `TransactionException` instead of failing in the middle of the transaction.
- Calls are synchronous FFI and block the isolate while a statement runs.
  There is no background isolate; keep statements short or use your own
  isolate.
- SQLite can roll a transaction back by itself (`INSERT OR ROLLBACK`,
  `RAISE(ROLLBACK)`, disk-full or I/O errors). If the action swallows the
  error, every later statement, COMMIT included, throws a non-retryable
  `TransactionException('transaction rolled back by an earlier error')`, so no
  write can slip out of the transaction. Cleanup (ROLLBACK, savepoint rollback
  and release) is a no-op then, and the connection stays usable.
- A SQL string with more than one statement is rejected with `ArgumentError`.

Never issue `BEGIN`, `COMMIT` or `ROLLBACK` through `execute` or `tx.execute`;
use `transaction` and `tx.savepoint`.

## Capabilities

Dialect `sqlite`, positional placeholder `?`, transactional DDL, `RETURNING`,
savepoints and `lastInsertId` are supported. `concurrentWriters` is `false`.

`@name` parameters are bound natively by SQLite (no SQL rewriting). Only the
`@name` form is supported for `named`; `:name` and `$name` are not.
Positional parameters use `?`. Giving both throws `ArgumentError`; so does a
parameter list that does not match the statement (the message never contains
the values).

`affectedRows` is 0 for read-only statements and for statements that changed
nothing, including DDL. Otherwise it is the number of rows changed.
`lastInsertId` is the last insert rowid, only when the statement changed rows
and the rowid differs from before the statement, else `null`. Re-inserting the
rowid that was just freed (insert, delete, insert again) or `INSERT OR REPLACE`
with an existing explicit rowid therefore reports `null`; use `RETURNING id` when you need the id in every case.

## Type mapping

SQLite is dynamically typed and the driver reports no column types, so values
are returned exactly as SQLite stores them; the adapter does not guess.

| Dart type | Bound as | Read back as |
|---|---|---|
| `null` | `NULL` | `null` |
| `int` | integer | `int` |
| `double` | real | `double` |
| `String` | text | `String` |
| `Uint8List` | blob | `Uint8List` |
| `bool` | integer 1 / 0 | `int` 0 / 1 (not `bool`) |
| `DateTime` | `toUtc().toIso8601String()` text | `String` (ISO-8601 UTC, not `DateTime`) |

This is a documented dialect difference: parse booleans and timestamps in your
code (for example `DateTime.parse(row['created_at'] as String)`).

## Errors

Mapping uses SQLite extended result codes only, never message text. `code` is
the extended code as a string and `cause` is the driver error.

- 2067 / 1555 / 2579 unique, 1299 not null, 787 foreign key, 275 check, other
  constraint codes (primary 19): `ConstraintViolationException`. The message is
  built from the kind and the code only, so bound values never leak.
- Primary 5 (BUSY) and 6 (LOCKED): `TransactionException(retryable: true)`.
- Primary 14 (CANTOPEN), 26 (NOTADB), 11 (CORRUPT), 10 (IOERR):
  `ConnectionException`.
- Primary 1 (syntax error, no such table or column): `QueryException` with the
  driver message.
- Everything else: `QueryException('Query failed [code]')`.

## Build note

`sqlite3` 3.x ships its native library through build hooks. Ship applications
with `dart build cli` (executable plus bundled library), not with
`dart compile exe`, which does not bundle the library (see ADR-009 and DX-004).
