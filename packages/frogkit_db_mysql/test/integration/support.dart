import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/frogkit_db_mysql.dart';

/// Connection URL of the test server, or null when not configured.
final String? testUrl = Platform.environment['FROGKIT_TEST_MYSQL_URL'];

/// Expected dialect (`mysql` or `mariadb`), or null when not configured.
final String? testDialect = Platform.environment['FROGKIT_TEST_MYSQL_DIALECT'];

/// Why integration tests are skipped, or null when they run.
final String? skipReason = testUrl == null
    ? 'FROGKIT_TEST_MYSQL_URL is not set (see README: running integration '
        'tests locally)'
    : null;

/// A short random id, unique per test.
String randomId() => Random.secure().nextInt(1 << 32).toRadixString(36);

/// The test URL with replaced parts (for failure cases).
String urlWith({
  int? port,
  String? password,
  String? sslMode,
  String? host,
}) {
  final uri = Uri.parse(testUrl!);
  final user = uri.userInfo.split(':').first;
  return uri
      .replace(
        host: host ?? uri.host,
        port: port ?? uri.port,
        userInfo: password == null ? uri.userInfo : '$user:$password',
        queryParameters:
            sslMode == null ? uri.queryParameters : {'sslMode': sslMode},
      )
      .toString();
}

/// Opens a connection kind under test.
typedef Opener = Future<DatabaseConnection> Function();

/// Both adapters under test, by name.
final Map<String, Opener> openers = {
  'connection': () => MysqlConnection.open(testUrl!),
  'pool': () => MysqlPool.open(testUrl!, maxConnections: 3),
};

/// Server threads of the test user, excluding the admin session [adminId].
Future<int> threadCount(DatabaseConnection admin, int adminId) async {
  final r = await admin.execute(
    'SELECT count(*) AS n FROM information_schema.PROCESSLIST '
    "WHERE USER = SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AND ID <> @id",
    named: {'id': adminId},
  );
  return r.rows.single.get<int>('n');
}

/// Thread count after waiting up to two seconds for the server to reap
/// closed sessions.
Future<int> threadsAfterClose(DatabaseConnection admin, int adminId) async {
  var n = await threadCount(admin, adminId);
  for (var i = 0; i < 40 && n > 0; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    n = await threadCount(admin, adminId);
  }
  return n;
}

/// A TCP proxy to the test server; [stop] closes the listener and every
/// proxied socket, so later connects are refused.
final class TestProxy {
  TestProxy._(this._server);

  final ServerSocket _server;
  final List<Socket> _sockets = [];

  /// Starts a proxy for the test server on a free local port.
  static Future<TestProxy> start() async {
    final target = Uri.parse(testUrl!);
    final proxy = TestProxy._(await ServerSocket.bind('127.0.0.1', 0));
    proxy._server.listen((client) async {
      final Socket upstream;
      try {
        upstream = await Socket.connect(target.host, target.port);
      } on Object {
        client.destroy();
        return;
      }
      proxy._sockets
        ..add(client)
        ..add(upstream);
      unawaited(client.cast<List<int>>().pipe(upstream).catchError((_) {}));
      unawaited(upstream.cast<List<int>>().pipe(client).catchError((_) {}));
    });
    return proxy;
  }

  /// The local port.
  int get port => _server.port;

  /// Closes the listener and all proxied sockets.
  Future<void> stop() async {
    await _server.close();
    for (final s in _sockets) {
      s.destroy();
    }
  }
}
