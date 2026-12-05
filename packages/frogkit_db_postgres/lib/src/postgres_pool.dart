import 'dart:async';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:frogkit_db_postgres/src/postgres_config.dart';
import 'package:frogkit_db_postgres/src/session_executor.dart';
import 'package:postgres/postgres.dart' as pg;

/// Zone key holding the pools whose transaction action is running.
final Object _insideKey = Object();

/// A pool of PostgreSQL sessions. `execute` and `transaction` run
/// concurrently on pooled sessions; a transaction stays on one session.
///
/// Using the pool instead of the `tx` inside a transaction of a pool with
/// `maxConnections: 1` waits for the pool's connect timeout and then throws
/// `ConnectionException`.
final class PostgresPool implements DatabaseConnection {
  PostgresPool._(this._pool);

  final pg.Pool<void> _pool;
  bool _closed = false;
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
      await pool.close(force: true).onError<Object>((_, __) {});
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not open pool',
          code: mapPgError(e).code,
          cause: e,
        ),
        st,
      );
    }
    return PostgresPool._(pool);
  }

  @override
  DatabaseCapabilities get capabilities => postgresCapabilities;

  @override
  bool get isClosed => _closed;

  /// Runs [operation] and remembers it until it finishes, so `close` can wait.
  Future<T> _track<T>(Future<T> Function() operation) async {
    if (_closed) throw ConnectionException('connection is closed');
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
      _track(
        () => _withSession(
          (connection) => runStatement(connection, sql, positional, named),
        ),
      );

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) => _track(
        () => _withSession((connection) async {
          final session = _PooledSession(connection);
          try {
            return await session.transaction(
              (tx) => runZoned(
                () => action(tx),
                zoneValues: {
                  _insideKey: {
                    ...?(Zone.current[_insideKey] as Set<PostgresPool>?),
                    this,
                  },
                },
              ),
            );
          } finally {
            await session.close();
          }
        }),
      );

  /// Runs [body] on a pooled driver connection. Only failures to acquire the
  /// connection become `ConnectionException`; everything thrown by [body]
  /// passes through unchanged.
  Future<T> _withSession<T>(
    Future<T> Function(pg.Connection connection) body,
  ) async {
    var acquired = false;
    try {
      return await _pool.withConnection((connection) {
        acquired = true;
        return body(connection);
      });
    } on Object catch (e, st) {
      if (acquired) rethrow;
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not acquire a pooled session',
          code: mapPgError(e).code,
          cause: e,
        ),
        st,
      );
    }
  }

  /// Waits for in-flight work, then closes all sessions. Idempotent. Throws
  /// `TransactionException` when called from inside a transaction action of
  /// this pool (it would wait for itself). If closing fails, the pool stays
  /// closed (new work throws `ConnectionException`), the error is rethrown
  /// and `close` may be retried.
  @override
  Future<void> close() {
    final inside = Zone.current[_insideKey] as Set<PostgresPool>?;
    if (inside != null && inside.contains(this)) {
      return Future<void>.error(
        TransactionException('cannot close from inside a transaction'),
      );
    }
    _closed = true;
    return _closing ??= _shutdown()..catchError((Object _) => _closing = null);
  }

  Future<void> _shutdown() async {
    await Future.wait(_inFlight.toList());
    await _pool.close();
  }
}

/// One pooled driver connection, used for a single transaction. The pool
/// owns the connection, so closing the session does nothing.
class _PooledSession extends PostgresSession {
  _PooledSession(this.driver);

  @override
  final pg.Connection driver;

  @override
  Future<void> closeSession() async {}
}
