import 'package:frogkit_db_core/src/capabilities.dart';
import 'package:frogkit_db_core/src/query_executor.dart';

/// A database connection. It may be backed by a single driver connection or a
/// driver pool; the adapter decides.
///
/// Concurrency: single-session adapters serialize statements and
/// transactions; pooled adapters may run them concurrently. Inside
/// [transaction] only the given `tx` runs in the transaction. On a
/// single-session connection, calling `execute`, `transaction` or `close` on
/// the connection itself from inside the action throws `TransactionException`
/// (it would deadlock). `tx` is invalid once its action completes and then
/// throws `TransactionException`.
abstract interface class DatabaseConnection implements QueryExecutor {
  /// What this connection's dialect supports.
  DatabaseCapabilities get capabilities;

  /// Runs [action] in a transaction: commits when it completes, rolls back and
  /// rethrows when it throws.
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action);

  /// Closes the connection. Idempotent. `execute` after close throws
  /// `ConnectionException`.
  Future<void> close();

  /// Whether [close] has been called.
  bool get isClosed;
}

/// An open transaction.
abstract interface class Transaction implements QueryExecutor {
  /// Runs [action] in a savepoint: releases it when [action] completes, rolls
  /// back to it and rethrows when it throws.
  ///
  /// Throws `UnsupportedFeatureException` when `capabilities.savepoints` is
  /// false.
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action);
}
