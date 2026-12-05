# frogkit_db_core

Pure-Dart database SPI for FrogKit: connection, transaction, parameterized
query, row/result, exception hierarchy and capabilities. No driver dependency,
no pool type, no SQL generation. Adapters (`frogkit_db_postgres`,
`frogkit_db_mysql`, `frogkit_db_sqlite`) implement these interfaces.

## Transaction semantics

- `DatabaseConnection.transaction` commits when the action completes and rolls
  back and rethrows when it throws.
- `Transaction.savepoint` follows the same rule for a nested part; it throws
  `UnsupportedFeatureException` when `capabilities.savepoints` is false.
- `close()` is idempotent; `execute` after close throws `ConnectionException`.
- A connection may be backed by one driver connection or a pool; the adapter
  decides.

## Parameter rules

- Values are always bound, never interpolated into SQL.
- Pass either `positional` or `named`, never both.
- Named parameters use `@name` (portable form). Positional parameters use the
  dialect's native placeholder, given by
  `capabilities.positionalPlaceholder` (`?` or `$1`). Core does no SQL
  rewriting.
- Supported value types: `null`, `bool`, `int`, `double`, `String`, `DateTime`
  (UTC), `Uint8List`. Adapters must normalize outbound values to these types
  (drivers return bools and timestamps differently); core does no
  normalization.

## Capabilities

Dialect differences are reported, not hidden. `DatabaseCapabilities` exposes
`dialect`, `positionalPlaceholder`, `transactionalDdl`, `returning`,
`savepoints`, `lastInsertId` and `concurrentWriters`; callers check them
instead of assuming behavior.

## Exceptions

`DatabaseException` carries `message`, a nullable `code` (SQLSTATE, MySQL
errno or SQLite extended code) and `cause`. Subclasses: `ConnectionException`,
`QueryException`, `ConstraintViolationException` (`kind`),
`TransactionException` (`retryable`), `UnsupportedFeatureException`.
`toString` prints type, message and code. Adapters must strip bound
parameter values from driver messages before building `message`; `cause` may
contain raw driver text and must not be logged verbatim.

## Usage

```dart
final caps = db.capabilities;
await db.transaction((tx) async {
  await tx.execute(
    'INSERT INTO items (name) VALUES (@name)',
    named: {'name': 'a'},
  );
  if (caps.savepoints) {
    await tx.savepoint((sp) => sp.execute('DELETE FROM items'));
  }
});
```

## Adapter authors

`TransactionalConnection` implements `transaction` and `savepoint` over one
driver session (serialized, with rollback on error). Implement
`executeOnSession` and `closeSession`; override the SQL hooks if needed.
A `Transaction` used after its action completes throws `TransactionException`.
Inside a savepoint action use the savepoint's own `tx`; calling the enclosing
`tx` there throws `TransactionException` instead of hanging. Commit waits for
queued statements on the `tx`; a failed rollback leaves the transaction open,
so discard the session.
Statements on a `tx` are queued, so `Future.wait` on one `tx` never overlaps.
Calling a connection that an enclosing transaction holds (including through
another connection's transaction) throws `TransactionException` instead of
deadlocking; use the `tx`. BEGIN/COMMIT failures surface as
`TransactionException`. If a rollback fails, the session is marked broken and
later calls throw `ConnectionException` (reopen it). `close` is marked done
only after `closeSession` succeeds, so a failed close can be retried.

## Stability

0.x: breaking changes allowed until M6; SPI changes break all adapters.
