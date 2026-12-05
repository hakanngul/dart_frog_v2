// Draft of the DB-002 SPI (local copy for the DB-001 spike, approach A).
import 'dart:typed_data';

enum PositionalPlaceholder { questionMark, dollarNumbered }

final class DatabaseCapabilities {
  const DatabaseCapabilities({
    required this.dialect,
    required this.positionalPlaceholder,
    this.transactionalDdl = false,
    this.returning = false,
    this.savepoints = false,
    this.lastInsertId = false,
    this.concurrentWriters = false,
  });
  final String dialect;
  final PositionalPlaceholder positionalPlaceholder;
  final bool transactionalDdl;
  final bool returning;
  final bool savepoints;
  final bool lastInsertId;
  final bool concurrentWriters;
}

final class Row {
  Row(this.columns, this.values);
  final List<String> columns;
  final List<Object?> values;

  Object? operator [](String column) {
    final i = columns.indexOf(column);
    if (i < 0) throw ArgumentError.value(column, 'column', 'unknown column');
    return values[i];
  }

  Object? valueAt(int index) => values[index];
  T get<T>(String column) => this[column] as T;
  Map<String, Object?> toMap() => {
        for (var i = 0; i < columns.length; i++) columns[i]: values[i],
      };
}

final class QueryResult {
  QueryResult({
    required this.columns,
    required this.rows,
    this.affectedRows = 0,
    this.lastInsertId,
  });
  final List<String> columns;
  final List<Row> rows;
  final int affectedRows;
  final Object? lastInsertId;
  bool get isEmpty => rows.isEmpty;
}

abstract interface class QueryExecutor {
  /// Named parameters use `@name` (portable form); positional use the
  /// adapter's native placeholder. At most one of the two may be non-empty.
  /// Value types: null, bool, int, double, String, DateTime (UTC), Uint8List.
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  });
}

abstract interface class DatabaseConnection implements QueryExecutor {
  DatabaseCapabilities get capabilities;
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action);
  Future<void> close();
  bool get isClosed;
}

abstract interface class Transaction implements QueryExecutor {
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action);
}

// --- Exceptions -----------------------------------------------------------

enum ConstraintKind { unique, foreignKey, notNull, check, unknown }

class DatabaseException implements Exception {
  DatabaseException(this.message, {this.code, this.cause});
  final String message;
  final String? code;
  final Object? cause;
  @override
  String toString() => '$runtimeType: $message${code == null ? '' : ' [$code]'}';
}

class ConnectionException extends DatabaseException {
  ConnectionException(super.message, {super.code, super.cause});
}

class QueryException extends DatabaseException {
  QueryException(super.message, {super.code, super.cause});
}

class ConstraintViolationException extends DatabaseException {
  ConstraintViolationException(super.message,
      {required this.kind, super.code, super.cause});
  final ConstraintKind kind;
}

class TransactionException extends DatabaseException {
  TransactionException(super.message,
      {this.retryable = false, super.code, super.cause});
  final bool retryable;
}

class UnsupportedFeatureException extends DatabaseException {
  UnsupportedFeatureException(super.message, {super.code, super.cause});
}

/// Convenience used by tests for byte comparison.
bool bytesEqual(Uint8List a, List<int> b) =>
    a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);
