/// Kind of a violated constraint.
enum ConstraintKind {
  /// Unique or primary key violation.
  unique,

  /// Foreign key violation.
  foreignKey,

  /// NOT NULL violation.
  notNull,

  /// CHECK violation.
  check,

  /// Violation whose kind could not be determined.
  unknown,
}

/// Base type of all database errors raised through the SPI.
class DatabaseException implements Exception {
  /// Creates an exception with a [message] and optional [code] and [cause].
  DatabaseException(this.message, {this.code, this.cause});

  /// Human-readable description. Adapters must strip bound parameter values
  /// from driver messages before building it.
  final String message;

  /// SQLSTATE, MySQL errno or SQLite extended result code, as a string.
  final String? code;

  /// The underlying driver error, if any. It may contain raw driver text
  /// (including parameter values) and must not be logged verbatim.
  final Object? cause;

  @override
  String toString() =>
      // ignore: no_runtimetype_tostring
      '$runtimeType: $message${code == null ? '' : ' [$code]'}';
}

/// The connection could not be opened, was lost, or is closed.
class ConnectionException extends DatabaseException {
  /// Creates a [ConnectionException].
  ConnectionException(super.message, {super.code, super.cause});
}

/// A statement failed (syntax error, missing table, ...).
class QueryException extends DatabaseException {
  /// Creates a [QueryException].
  QueryException(super.message, {super.code, super.cause});
}

/// A constraint was violated.
class ConstraintViolationException extends DatabaseException {
  /// Creates a [ConstraintViolationException] of the given [kind].
  ConstraintViolationException(
    super.message, {
    required this.kind,
    super.code,
    super.cause,
  });

  /// Which kind of constraint was violated.
  final ConstraintKind kind;
}

/// A transaction failed (begin, commit, rollback, deadlock, serialization).
class TransactionException extends DatabaseException {
  /// Creates a [TransactionException].
  TransactionException(
    super.message, {
    this.retryable = false,
    super.code,
    super.cause,
  });

  /// True for deadlock/serialization failures that may succeed on retry.
  final bool retryable;
}

/// The operation is not supported by the dialect or adapter.
class UnsupportedFeatureException extends DatabaseException {
  /// Creates an [UnsupportedFeatureException].
  UnsupportedFeatureException(super.message, {super.code, super.cause});
}
