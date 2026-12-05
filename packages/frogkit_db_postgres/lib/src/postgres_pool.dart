import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:frogkit_db_postgres/src/postgres_config.dart';
import 'package:frogkit_db_postgres/src/session_executor.dart';
import 'package:postgres/postgres.dart' as pg;

/// Zone key holding the transactions whose queue a running savepoint holds.
final Object _heldKey = Object();

/// A pool of PostgreSQL sessions. `execute` and `transaction` run
/// concurrently on pooled sessions; a transaction stays on one session.
///
/// A pool with `maxConnections: 1` deadlocks when code inside a transaction
/// uses the pool instead of the `tx`.
final class PostgresPool implements DatabaseConnection {
  PostgresPool._(this._pool);

  final pg.Pool<void> _pool;
  Future<void>? _closing;
  final Set<Future<void>> _inFlight = {};

  /// Opens a pool from `postgres://user:pass@host:port/db?sslMode=...` and
  /// checks that the server is reachable.
  ///
  /// Throws [ArgumentError] for an invalid URL and [ConnectionException] when
  /// the server cannot be reached or rejects the login.
  static Future<PostgresPool> open(
    String url, {
    int maxConnections = 5,
    String applicationName = 'frogkit',
  }) async {
    final config = PostgresConfig.parse(
      url,
      maxConnections: maxConnections,
      applicationName: applicationName,
    );
    final pool = pg.Pool<void>.withEndpoints(
      [config.toEndpoint()],
      settings: pg.PoolSettings(
        maxConnectionCount: config.maxConnections,
        applicationName: config.applicationName,
        timeZone: 'UTC',
        sslMode: config.sslMode,
      ),
    );
    try {
      await pool.execute('SELECT 1');
    } on Object catch (e, st) {
      await pool.close(force: true);
      Error.throwWithStackTrace(mapPgError(e), st);
    }
    return PostgresPool._(pool);
  }

  @override
  DatabaseCapabilities get capabilities => postgresCapabilities;

  @override
  bool get isClosed => _closing != null;

  /// Runs [operation] and remembers it until it finishes, so `close` can wait.
  Future<T> _track<T>(Future<T> Function() operation) async {
    if (isClosed) throw ConnectionException('connection is closed');
    final running = operation();
    final done = running.then<void>((_) {}, onError: (Object _) {});
    _inFlight.add(done);
    try {
      return await running;
    } finally {
      _inFlight.remove(done);
    }
  }

  @override
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  }) =>
      _track(() => runStatement(_pool, sql, positional, named));

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) =>
      _track(() => _transaction(action));

  Future<T> _transaction<T>(Future<T> Function(Transaction tx) action) async {
    try {
      return await _pool.runTx((session) async {
        final tx = _PoolTransaction(session);
        try {
          final result = await action(tx);
          await tx._tail;
          return result;
        } on Object {
          tx._active = false;
          await tx._tail;
          rethrow;
        } finally {
          tx._active = false;
        }
      });
    } on Object catch (e, st) {
      // BEGIN/COMMIT failures and lost connections come from the driver;
      // errors from `action` are already core exceptions or the caller's own.
      if (e is pg.PgException || e is SocketException) {
        Error.throwWithStackTrace(mapPgError(e), st);
      }
      rethrow;
    }
  }

  /// Waits for in-flight work, then closes all sessions. Idempotent.
  @override
  Future<void> close() => _closing ??= _shutdown();

  Future<void> _shutdown() async {
    await Future.wait(_inFlight.toList());
    await _pool.close();
  }
}

class _PoolTransaction implements Transaction {
  _PoolTransaction(this._session, [List<int>? counter])
      : _counter = counter ?? [0];

  final pg.Session _session;

  /// Savepoint counter shared by a transaction and its savepoints.
  final List<int> _counter;
  Future<void> _tail = Future<void>.value();
  bool _active = true;
  bool _holding = false;

  Future<T> _serial<T>(Future<T> Function() body) {
    final held = Zone.current[_heldKey] as Set<_PoolTransaction>?;
    if (_holding && held != null && held.contains(this)) {
      return Future<T>.error(
        TransactionException('use the savepoint tx passed to the action'),
      );
    }
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    return previous.then((_) async {
      try {
        if (!_active) {
          throw TransactionException('transaction is no longer active');
        }
        return await body();
      } finally {
        done.complete();
      }
    });
  }

  @override
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  }) =>
      _serial(() => runStatement(_session, sql, positional, named));

  @override
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action) {
    final held = <_PoolTransaction>{
      ...(Zone.current[_heldKey] as Set<_PoolTransaction>? ?? const {}),
      this,
    };
    return _serial(() async {
      _holding = true;
      try {
        final name = 'sp_${_counter[0]++}';
        await runStatement(_session, 'SAVEPOINT $name', const [], const {});
        final sp = _PoolTransaction(_session, _counter);
        try {
          final result = await runZoned(
            () => action(sp),
            zoneValues: {_heldKey: held},
          );
          await sp._tail;
          sp._active = false;
          await runStatement(
            _session,
            'RELEASE SAVEPOINT $name',
            const [],
            const {},
          );
          return result;
        } on Object {
          sp._active = false;
          await sp._tail;
          for (final sql in [
            'ROLLBACK TO SAVEPOINT $name',
            'RELEASE SAVEPOINT $name',
          ]) {
            await runStatement(_session, sql, const [], const {})
                .then<void>((_) {}, onError: (Object _) {});
          }
          rethrow;
        }
      } finally {
        _holding = false;
      }
    });
  }
}
