# S3 review — open notes (severity: note)
- packages/frogkit_db_mysql/lib/src/placeholder_rewriter.dart:78: a non-ASCII char right after `@` (`@ä`) is sent as a user variable (NULL) instead of ArgumentError.
- packages/frogkit_db_mysql/test/integration/support.dart:86: proxy may leak sockets accepted right before `stop()`; poll loop makes a test failure unlikely.
- packages/frogkit_db_sqlite: lastInsertId is null when an insert reuses the just-freed rowid or INSERT OR REPLACE keeps an explicit rowid (documented; RETURNING recommended).
- .github/workflows/frogkit_packages.yaml: postgres unit-job min_coverage 95 (spec said 100) because the ServerException branch is integration-only; integration enforces 100%.
- .github/workflows/frogkit_packages.yaml: mariadb leg uses MYSQL_* env names (deprecated aliases); switch to MARIADB_* if the first CI run fails to start.
- MySQL BINARY/VARBINARY read back lossy (driver utf8-decodes); documented, use BLOB.
- New CI jobs (mysql_integration legs, conformance steps, coverage_excludes) not yet run on GitHub.
