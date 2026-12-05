import 'dart:io';
import 'dart:math';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/frogkit_db_postgres.dart';

/// Connection URL of the test server, or null when not configured.
final String? testUrl = Platform.environment['FROGKIT_TEST_POSTGRES_URL'];

/// Why integration tests are skipped, or null when they run.
final String? skipReason = testUrl == null
    ? 'FROGKIT_TEST_POSTGRES_URL is not set (see README: running integration '
        'tests locally)'
    : null;

/// A short random id, unique per test.
String randomId() => Random.secure().nextInt(1 << 32).toRadixString(36);

/// The test URL with replaced parts (for failure cases).
String urlWith({int? port, String? password}) {
  final uri = Uri.parse(testUrl!);
  final user = uri.userInfo.split(':').first;
  return uri
      .replace(
        port: port ?? uri.port,
        userInfo: password == null ? uri.userInfo : '$user:$password',
      )
      .toString();
}

/// Opens a connection kind under test with the given `application_name`.
typedef Opener = Future<DatabaseConnection> Function(String applicationName);

/// Both adapters under test, by name.
final Map<String, Opener> openers = {
  'connection': (app) =>
      PostgresConnection.open(testUrl!, applicationName: app),
  'pool': (app) => PostgresPool.open(
        testUrl!,
        maxConnections: 3,
        applicationName: app,
      ),
};

/// Number of server sessions that carry [applicationName].
Future<int> sessionCount(
  DatabaseConnection admin,
  String applicationName,
) async {
  final r = await admin.execute(
    'SELECT count(*) AS n FROM pg_stat_activity '
    'WHERE application_name = @app',
    named: {'app': applicationName},
  );
  return r.rows.single.get<int>('n');
}

/// Session count after waiting up to two seconds for the server to reap
/// closed sessions (backends exit shortly after the client's Terminate).
Future<int> sessionsAfterClose(
  DatabaseConnection admin,
  String applicationName,
) async {
  var n = await sessionCount(admin, applicationName);
  for (var i = 0; i < 40 && n > 0; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    n = await sessionCount(admin, applicationName);
  }
  return n;
}
