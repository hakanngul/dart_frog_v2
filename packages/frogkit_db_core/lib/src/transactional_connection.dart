import 'dart:async';

import 'package:frogkit_db_core/src/database_connection.dart';
import 'package:frogkit_db_core/src/exceptions.dart';
import 'package:frogkit_db_core/src/query_result.dart';

final Object _lockKey = Object();

/// Base class for adapter authors: implements transaction and savepoint
/// orchestration over a single driver session.
///
/// Adapters implement [executeOnSession] and [closeSession] (and override the
/// SQL hooks when the dialect differs). All statements and transactions on
/// one instance are serialized, so concurrent `transaction` calls never
/// interleave BEGIN/COMMIT. Pooled adapters that need concurrency should not
/// use this class for the pool itself, only per checked-out session.
abstract class TransactionalConnection implements DatabaseConnection {
  bool _closed = false;
  int _savepointCounter = 0;
  Future<void> _tail = Future<void>.value();

  /// Runs [sql] on the driver session. Called only while the session lock is
  /// held, after argument and closed-state checks.
  Future<QueryResult> executeOnSession(
    String sql,
    List<Object?> positional,
    Map<String, Object?> named,
  );

  /// Closes the driver session. Called once.
  Future<void> closeSession();

  /// SQL that starts a transaction.
  String get beginSql => 'BEGIN';

  /// SQL that commits a transaction.
  String get commitSql => 'COMMIT';

  /// SQL that rolls back a transaction.
  String get rollbackSql => 'ROLLBACK';

  /// SQL that creates savepoint [name].
  String savepointSql(String name) => 'SAVEPOINT $name';

  /// SQL that releases savepoint [name].
  String releaseSavepointSql(String name) => 'RELEASE SAVEPOINT $name';

  /// SQL that rolls back to savepoint [name].
  String rollbackToSavepointSql(String name) => 'ROLLBACK TO SAVEPOINT $name';

  @override
  bool get isClosed => _closed;

  @override
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  }) =>
      _locked(() => _run(sql, positional, named));

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) =>
      _locked(() async {
        await _run(beginSql);
        final tx = _SessionTransaction(this);
        try {
          final result = await runZoned(
            () => action(tx),
            zoneValues: {_lockKey: this},
          );
          tx._active = false;
          await _run(commitSql);
          return result;
        } on Object {
          tx._active = false;
          await _tryRun(rollbackSql);
          rethrow;
        }
      });

  @override
  Future<void> close() => _locked(() async {
        if (_closed) return;
        _closed = true;
        await closeSession();
      });

  Future<QueryResult> _run(
    String sql, [
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  ]) {
    if (_closed) throw ConnectionException('connection is closed');
    if (positional.isNotEmpty && named.isNotEmpty) {
      throw ArgumentError('positional and named are mutually exclusive');
    }
    return executeOnSession(sql, positional, named);
  }

  /// Runs cleanup SQL; a failure must not hide the original error.
  Future<void> _tryRun(String sql) async {
    try {
      await _run(sql);
    } on Object {
      // Ignored on purpose: the caller rethrows the original error.
    }
  }

  Future<T> _locked<T>(Future<T> Function() body) async {
    if (identical(Zone.current[_lockKey], this)) {
      throw TransactionException(
        'use the tx passed to the action; the connection is held by this '
        'transaction',
      );
    }
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    await previous;
    try {
      return await body();
    } finally {
      done.complete();
    }
  }

  Future<T> _savepoint<T>(Future<T> Function(Transaction tx) action) async {
    if (!capabilities.savepoints) {
      throw UnsupportedFeatureException('savepoints are not supported');
    }
    final name = 'sp_${_savepointCounter++}';
    await _run(savepointSql(name));
    final tx = _SessionTransaction(this);
    try {
      final result = await action(tx);
      tx._active = false;
      await _run(releaseSavepointSql(name));
      return result;
    } on Object {
      tx._active = false;
      await _tryRun(rollbackToSavepointSql(name));
      await _tryRun(releaseSavepointSql(name));
      rethrow;
    }
  }
}

class _SessionTransaction implements Transaction {
  _SessionTransaction(this._connection);

  final TransactionalConnection _connection;
  bool _active = true;

  void _check() {
    if (!_active) {
      throw TransactionException('transaction is no longer active');
    }
  }

  @override
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  }) async {
    _check();
    return _connection._run(sql, positional, named);
  }

  @override
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action) async {
    _check();
    return _connection._savepoint(action);
  }
}
