import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:frogkit_db_postgres/src/postgres_config.dart';
import 'package:frogkit_db_postgres/src/session_executor.dart';
import 'package:postgres/postgres.dart' as pg;

/// A pool of PostgreSQL sessions. `execute` and `transaction` run
/// concurrently on pooled sessions; a transaction stays on one session.
///
/// Using the pool instead of the `tx` inside a transaction of a pool with
/// `maxConnections: 1` waits for the pool's connect timeout and then throws
/// `ConnectionException`.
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
      return await _pool.withConnection((connection) async {
        final session = _PooledSession(connection);
        try {
          return await session.transaction(action);
        } finally {
          await session.close();
        }
      });
    } on Object catch (e, st) {
      // Errors acquiring a session come from the driver; errors from `action`
      // are already core exceptions or the caller's own.
      final isDriverError =
          e is pg.PgException || e is SocketException || e is TimeoutException;
      Error.throwWithStackTrace(isDriverError ? mapPgError(e) : e, st);
    }
  }

  /// Waits for in-flight work, then closes all sessions. Idempotent. If it
  /// fails, it may be retried, but the pool is unusable: further use throws
  /// `ConnectionException`.
  @override
  Future<void> close() =>
      _closing ??= _shutdown()..catchError((Object _) => _closing = null);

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
