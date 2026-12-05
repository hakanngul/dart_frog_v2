import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:frogkit_db_postgres/src/postgres_config.dart';
import 'package:frogkit_db_postgres/src/session_executor.dart';
import 'package:postgres/postgres.dart' as pg;

/// A single PostgreSQL session. Statements and transactions are serialized;
/// use `PostgresPool` for concurrency.
final class PostgresConnection extends PostgresSession {
  PostgresConnection._(this._connection);

  final pg.Connection _connection;

  @override
  pg.Connection get driver => _connection;

  /// Opens a session from `postgres://user:pass@host:port/db?sslMode=...`.
  ///
  /// Throws [ArgumentError] for an invalid URL and [ConnectionException] for
  /// every other failure (unreachable server, login, TLS).
  static Future<PostgresConnection> open(
    String url, {
    String applicationName = 'frogkit',
  }) async {
    final config = PostgresConfig.parse(
      url,
      applicationName: applicationName,
    );
    try {
      final connection = await pg.Connection.open(
        config.toEndpoint(),
        settings: config.toSettings(),
      );
      return PostgresConnection._(connection);
    } on Object catch (e, st) {
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not open connection',
          code: mapPgError(e).code,
          cause: e,
        ),
        st,
      );
    }
  }

  @override
  Future<void> closeSession() => _connection.close();
}
