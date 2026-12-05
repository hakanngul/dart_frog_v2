# S2 review — open notes (severity: note)
- packages/frogkit_db_postgres/lib/src/postgres_pool.dart:109: driver errors while acquiring a pooled session in `transaction` are mapped without `sessionOpen`, so "pool is closing" (only after a failed close) becomes QueryException. Fix: `mapPgError(e, sessionOpen: _pool.isOpen)` or treat acquisition errors as ConnectionException.
- packages/frogkit_db_postgres/lib/src/error_mapper.dart:83-88: client-side failures while opening a new pooled connection on an open pool (TLS/SCRAM changes after open) map to QueryException.
- CI: `postgres_integration` job not yet run on GitHub; unit matrix job uses nominal min_coverage 1 for this package (coverage_excludes input of very_good_workflows@v2 unconfirmed).
- Not exercised by tests: pool acquire timeout (15s default), failing pool close.
- Process: S2 needed a third review round (connection-error classification); exception to the 2-round rule.
