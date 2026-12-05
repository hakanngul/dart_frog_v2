/// Placeholder style a dialect uses for positional parameters.
enum PositionalPlaceholder {
  /// `?`
  questionMark,

  /// `$1`, `$2`, ...
  dollarNumbered,
}

/// Describes what a database dialect supports. Differences are reported, not
/// hidden: callers inspect these flags and decide.
final class DatabaseCapabilities {
  /// Creates a capability description.
  const DatabaseCapabilities({
    required this.dialect,
    required this.positionalPlaceholder,
    this.transactionalDdl = false,
    this.returning = false,
    this.savepoints = false,
    this.lastInsertId = false,
    this.concurrentWriters = false,
  });

  /// Dialect name, e.g. `postgres`, `mysql`, `mariadb`, `sqlite`.
  final String dialect;

  /// Native positional placeholder style of the dialect.
  final PositionalPlaceholder positionalPlaceholder;

  /// Whether DDL statements can be rolled back inside a transaction.
  final bool transactionalDdl;

  /// Whether `INSERT/UPDATE/DELETE ... RETURNING` is supported.
  final bool returning;

  /// Whether `Transaction.savepoint` is supported.
  final bool savepoints;

  /// Whether `QueryResult.lastInsertId` is filled for inserts.
  final bool lastInsertId;

  /// Whether several connections can write concurrently.
  final bool concurrentWriters;
}
