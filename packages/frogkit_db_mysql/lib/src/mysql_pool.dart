import 'dart:async';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/src/error_mapper.dart';
import 'package:frogkit_db_mysql/src/mysql_config.dart';
import 'package:frogkit_db_mysql/src/session_executor.dart';
import 'package:mysql_dart/mysql_dart.dart' as my;

/// Zone key holding the pools whose transaction action is running.
final Object _insideKey = Object();

/// A pool of MySQL or MariaDB sessions. `execute` and `transaction` run
/// concurrently on pooled sessions; a transaction stays on one session.
///
/// With `maxConnections: 1`, using the pool instead of the `tx` inside a
/// transaction throws `TransactionException` (it would wait for itself).
final class MysqlPool implements DatabaseConnection {
  MysqlPool._(this._pool, this._maxConnections, this._dialect);

  final my.MySQLConnectionPool _pool;
  final int _maxConnections;
  final String _dialect;
  bool _closed = false;
  Future<void>? _closing;
  final Set<Future<void>> _inFlight = {};

  /// Opens a pool from `mysql://user:pass@host:port/db?sslMode=...` (or
  /// `mariadb://`) and checks that the server is reachable. Every pooled
  /// session has the UTC time zone.
  ///
  /// Throws [ArgumentError] for an invalid URL and [ConnectionException] when
  /// the server cannot be reached or rejects the login.
  static Future<MysqlPool> open(String url, {int maxConnections = 5}) async {
    final config = MysqlConfig.parse(url, maxConnections: maxConnections);
    final pool = my.MySQLConnectionPool(
      host: config.host,
      port: config.port,
      userName: config.user,
      password: config.password,
      databaseName: config.database,
      maxConnections: config.maxConnections,
      secure: config.secure,
      verifyServerCertificate: config.verifyServerCertificate,
      allowPublicKeyRetrieval: config.allowPublicKeyRetrieval,
      timeZone: '+00:00',
    );
    try {
      final dialect = await pool.withConnection(detectDialect);
      return MysqlPool._(pool, config.maxConnections, dialect);
    } on Object catch (e, st) {
      await pool.close().then<void>((_) {}, onError: (Object _) {});
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not open pool',
          code: mapMysqlError(e).code,
          cause: e,
        ),
        st,
      );
    }
  }

  @override
  DatabaseCapabilities get capabilities => mysqlCapabilities(_dialect);

  @override
  bool get isClosed => _closed;

  /// Runs [operation] and remembers it until it finishes, so `close` can wait.
  Future<T> _track<T>(Future<T> Function() operation) async {
    if (_closed) throw ConnectionException('connection is closed');
    final inside = Zone.current[_insideKey] as Set<MysqlPool>?;
    if (_maxConnections == 1 && inside != null && inside.contains(this)) {
      throw TransactionException(
        'use the tx passed to the action; the pool has a single connection',
      );
    }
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
          final session = _PooledSession(connection, _dialect);
          try {
            return await session.transaction(
              (tx) => runZoned(
                () => action(tx),
                zoneValues: {
                  _insideKey: {
                    ...?(Zone.current[_insideKey] as Set<MysqlPool>?),
                    this,
                  },
                },
              ),
            );
          } on Object {
            await _discardIfBroken(session, connection);
            rethrow;
          } finally {
            await session.close();
          }
        }),
      );

  /// After a failed transaction, a session whose rollback failed (core marks
  /// it broken) may still sit inside a transaction. Its driver connection is
  /// closed so the pool retires it instead of reusing it.
  Future<void> _discardIfBroken(
    _PooledSession session,
    my.MySQLConnection connection,
  ) async {
    try {
      await session.execute('SELECT 1');
    } on Object {
      await connection.close().then<void>((_) {}, onError: (Object _) {});
    }
  }

  /// Runs [body] on a pooled driver connection. Only failures to acquire the
  /// connection become `ConnectionException`; everything thrown by [body]
  /// passes through unchanged.
  Future<T> _withSession<T>(
    Future<T> Function(my.MySQLConnection connection) body,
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
          code: mapMysqlError(e).code,
          cause: e,
        ),
        st,
      );
    }
  }

  /// Waits for in-flight work, then closes all sessions. Idempotent. Throws
  /// `TransactionException` when called from inside a transaction action of
  /// this pool (it would wait for itself). If closing fails, the pool stays
  /// closed (new work throws `ConnectionException`) and the error is
  /// rethrown by every `close` call.
  @override
  Future<void> close() {
    final inside = Zone.current[_insideKey] as Set<MysqlPool>?;
    if (inside != null && inside.contains(this)) {
      return Future<void>.error(
        TransactionException('cannot close from inside a transaction'),
      );
    }
    _closed = true;
    return _closing ??= _shutdown();
  }

  Future<void> _shutdown() async {
    await Future.wait(_inFlight.toList());
    await _pool.close();
  }
}

/// One pooled driver connection, used for a single transaction. The pool
/// owns the connection, so closing the session does nothing.
class _PooledSession extends MysqlSession {
  _PooledSession(this.driver, super.dialect);

  @override
  final my.MySQLConnection driver;

  @override
  Future<void> closeSession() async {}
}
