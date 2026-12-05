# 0.1.0-dev.1

- Initial SPI: `QueryExecutor`, `DatabaseConnection`, `Transaction`, `Row`, `QueryResult`, `DatabaseCapabilities`, and the `DatabaseException` hierarchy.
- Add `TransactionalConnection`, a base class for adapter authors.
- 0.x: breaking changes allowed until M6; SPI changes break all adapters.
- Harden `TransactionalConnection` (held-connection set, per-`tx` queue, broken session after failed rollback, `TransactionException` for BEGIN/COMMIT, retryable `close`) and `Row` (unconditional length check, `toMap` first value wins).
- Savepoint re-entry on the enclosing `tx` throws; COMMIT drains the `tx` queue and keeps `ConstraintViolationException`.
