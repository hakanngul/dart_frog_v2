import 'dart:io';

import 'package:frogkit_db_conformance/frogkit_db_conformance.dart';
import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/frogkit_db_mysql.dart';
import 'package:test/test.dart';

final _urlEnv = Platform.environment['FROGKIT_TEST_MYSQL_URL'];

/// `mysql` or `mariadb`, depending on the server the URL points to.
final _dialect = Platform.environment['FROGKIT_TEST_MYSQL_DIALECT'] ?? 'mysql';

void main() {
  test('FROGKIT_TEST_MYSQL_URL is set when required', () {
    if (Platform.environment['FROGKIT_REQUIRE_MYSQL'] == 'true') {
      expect(
        _urlEnv,
        isNotNull,
        reason: 'must not be skipped when FROGKIT_REQUIRE_MYSQL=true',
      );
    }
  });

  final url = _urlEnv;
  if (url == null) return;

  final capabilities = DatabaseCapabilities(
    dialect: _dialect,
    positionalPlaceholder: PositionalPlaceholder.questionMark,
    savepoints: true,
    lastInsertId: true,
    concurrentWriters: true,
  );

  runConformanceSuite(
    name: '$_dialect connection',
    capabilities: capabilities,
    open: () => MysqlConnection.open(url),
  );
  runConformanceSuite(
    name: '$_dialect pool',
    capabilities: capabilities,
    open: () => MysqlPool.open(url, maxConnections: 3),
  );
}
