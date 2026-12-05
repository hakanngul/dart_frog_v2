import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/src/error_mapper.dart';
import 'package:frogkit_db_mysql/src/mysql_config.dart';
import 'package:frogkit_db_mysql/src/session_executor.dart';
import 'package:mysql_dart/mysql_dart.dart' as my;

const _connectTimeout = Duration(seconds: 10);

/// A single MySQL or MariaDB session. Statements and transactions are
/// serialized; use `MysqlPool` for concurrency.
final class MysqlConnection extends MysqlSession {
  MysqlConnection._(this._connection, super.dialect);

  final my.MySQLConnection _connection;

  @override
  my.MySQLConnection get driver => _connection;

  /// Opens a session from `mysql://user:pass@host:port/db?sslMode=...` (or
  /// `mariadb://`). The session time zone is UTC.
  ///
  /// Throws [ArgumentError] for an invalid URL and [ConnectionException] for
  /// every other failure (unreachable server, login, TLS).
  static Future<MysqlConnection> open(String url) async {
    final config = MysqlConfig.parse(url);
    my.MySQLConnection? connection;
    try {
      connection = await my.MySQLConnection.createConnection(
        host: config.host,
        port: config.port,
        userName: config.user,
        password: config.password,
        databaseName: config.database,
        secure: config.secure,
        verifyServerCertificate: config.verifyServerCertificate,
        allowPublicKeyRetrieval: config.allowPublicKeyRetrieval,
        socketTimeout: _connectTimeout,
      );
      await connection.connect(timeoutMs: _connectTimeout.inMilliseconds);
      await connection.execute("SET time_zone = '+00:00'");
      return MysqlConnection._(connection, await detectDialect(connection));
    } on Object catch (e, st) {
      await connection?.close().then<void>((_) {}, onError: (Object _) {});
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not open connection',
          code: mapMysqlError(e).code,
          cause: e,
        ),
        st,
      );
    }
  }

  @override
  Future<void> closeSession() => _connection.close();
}
