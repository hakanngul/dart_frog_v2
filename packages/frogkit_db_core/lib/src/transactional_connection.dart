import 'dart:async';

import 'package:frogkit_db_core/src/database_connection.dart';
import 'package:frogkit_db_core/src/exceptions.dart';
import 'package:frogkit_db_core/src/query_result.dart';

/// Zone key holding the transactions whose queue a running savepoint holds.
final Object _queueKey = Object();

/// Zone key holding the set of transactions that enclose the running code.
final Object _heldKey = Object();

/// Base class for adapter authors: implements transaction and savepoint
/// orchestration over a single driver session.
///
/// Adapters implement [executeOnSession] and [closeSession] (and override the
/// SQL hooks when the dialect differs). All statements and transactions on
/// one instance are serialized, so concurrent `transaction` calls never
/// interleave BEGIN/COMMIT. Pooled adapters that need concurrency should not
/// use this class for the pool itself, only per checked-out session.
///
/// If a rollback fails while handling an error, the session is marked broken:
/// later operations throw `ConnectionException`. The open transaction is NOT
/// rolled back then: adapters and callers must discard the session.
/// `close` marks the connection closed only after `closeSession` succeeds, so
/// a failed close can be retried.
abstract class TransactionalConnection implements DatabaseConnection {
  bool _closed = false;
  bool _broken = false;
  int _savepointCounter = 0;
  final _Queue _queue = _Queue();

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
        await _control(beginSql);
        final tx = _SessionTransaction(this);
        final held = <_SessionTransaction>{
          ...(Zone.current[_heldKey] as Set<_SessionTransaction>? ?? const {}),
          tx,
        };
        try {
          final result = await runZoned(
            () => action(tx),
            zoneValues: {_heldKey: held},
          );
          await tx._queue.drain();
          tx._active = false;
          await _control(commitSql);
          return result;
        } on Object {
          tx._active = false;
          await tx._queue.drain();
          await _tryRun(rollbackSql);
          rethrow;
        }
      });

  @override
  Future<void> close() => _locked(() async {
        if (_closed) return;
        await closeSession();
        _closed = true;
      });

  Future<QueryResult> _run(
    String sql, [
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  ]) {
    if (_closed) throw ConnectionException('connection is closed');
    if (_broken) {
      throw ConnectionException(
        'session is broken after a failed rollback; reopen the connection',
      );
    }
    if (positional.isNotEmpty && named.isNotEmpty) {
      throw ArgumentError('positional and named are mutually exclusive');
    }
    return executeOnSession(sql, positional, named);
  }

  /// Runs BEGIN/COMMIT; failures surface as [TransactionException].
  Future<void> _control(String sql) async {
    try {
      await _run(sql);
    } on Object catch (e) {
      if (e is TransactionException ||
          e is ConnectionException ||
          e is ConstraintViolationException) {
        rethrow;
      }
      throw TransactionException(
        e is DatabaseException ? e.message : 'transaction control failed',
        code: e is DatabaseException ? e.code : null,
        cause: e is DatabaseException ? (e.cause ?? e) : e,
      );
    }
  }

  /// Runs cleanup SQL; a failure must not hide the original error, but it
  /// marks the session broken.
  Future<void> _tryRun(String sql) async {
    try {
      await _run(sql);
    } on Object {
      _broken = true;
    }
  }

  Future<T> _locked<T>(Future<T> Function() body) {
    final held = Zone.current[_heldKey] as Set<_SessionTransaction>?;
    if (held != null &&
        held.any((t) => identical(t._connection, this) && t._active)) {
      throw TransactionException(
        'use the tx passed to the action; the connection is held by this '
        'transaction',
      );
    }
    return _queue.run(body);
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

/// Runs async bodies one at a time, in call order.
class _Queue {
  Future<void> _tail = Future<void>.value();

  /// Completes when everything queued so far has finished.
  Future<void> drain() => _tail;

  Future<T> run<T>(Future<T> Function() body) async {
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
}

class _SessionTransaction implements Transaction {
  _SessionTransaction(this._connection);

  final TransactionalConnection _connection;
  final _Queue _queue = _Queue();
  bool _active = true;

  /// True while a savepoint action holds this transaction's queue.
  bool _holding = false;

  Future<T> _serial<T>(Future<T> Function() body) {
    final held = Zone.current[_queueKey] as Set<_SessionTransaction>?;
    if (_holding && held != null && held.contains(this)) {
      return Future<T>.error(
        TransactionException('use the savepoint tx passed to the action'),
      );
    }
    return _queue.run(() {
      if (!_active) {
        throw TransactionException('transaction is no longer active');
      }
      return body();
    });
  }

  @override
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  }) =>
      _serial(() => _connection._run(sql, positional, named));

  @override
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action) {
    final held = <_SessionTransaction>{
      ...(Zone.current[_queueKey] as Set<_SessionTransaction>? ?? const {}),
      this,
    };
    return _serial(() async {
      _holding = true;
      try {
        return await _connection._savepoint(
          (sp) => runZoned(() => action(sp), zoneValues: {_queueKey: held}),
        );
      } finally {
        _holding = false;
      }
    });
  }
}
