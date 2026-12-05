import 'dart:io';

import 'package:frogkit_db_conformance/frogkit_db_conformance.dart';
import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/frogkit_db_postgres.dart';
import 'package:test/test.dart';

final _urlEnv = Platform.environment['FROGKIT_TEST_POSTGRES_URL'];

const _capabilities = DatabaseCapabilities(
  dialect: 'postgres',
  positionalPlaceholder: PositionalPlaceholder.dollarNumbered,
  transactionalDdl: true,
  returning: true,
  savepoints: true,
  concurrentWriters: true,
);

void main() {
  test('FROGKIT_TEST_POSTGRES_URL is set when required', () {
    if (Platform.environment['FROGKIT_REQUIRE_POSTGRES'] == 'true') {
      expect(
        _urlEnv,
        isNotNull,
        reason: 'must not be skipped when FROGKIT_REQUIRE_POSTGRES=true',
      );
    }
  });

  final url = _urlEnv;
  if (url == null) return;

  runConformanceSuite(
    name: 'postgres connection',
    capabilities: _capabilities,
    open: () => PostgresConnection.open(url),
  );
  runConformanceSuite(
    name: 'postgres pool',
    capabilities: _capabilities,
    open: () => PostgresPool.open(url, maxConnections: 3),
  );
}
