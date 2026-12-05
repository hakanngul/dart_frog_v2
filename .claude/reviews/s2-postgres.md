# S2 review — open notes (severity: note)
- CI: `postgres_integration` job not yet run on GitHub; unit matrix job uses nominal min_coverage 1 for this package (coverage_excludes input of very_good_workflows@v2 unconfirmed).
- Not exercised by tests: pool acquire timeout (15s default), failing pool close.
- Process: S2 needed a third review round (connection-error classification); exception to the 2-round rule.
- (post-merge fixes, PR #5) packages/frogkit_db_postgres/lib/src/postgres_pool.dart:91-95: pool `execute('BEGIN')` no longer errors (driver check dropped); connection is disposed and rolled back silently. Optional fix: throw TransactionException if `transactionStatus != idle` after the statement.
- (post-merge fixes) postgres_pool.dart:127-133: a driver dispose error after the callback ran passes through unmapped (rare).
