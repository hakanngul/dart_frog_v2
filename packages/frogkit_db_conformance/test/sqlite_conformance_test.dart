import 'dart:io';

import 'package:frogkit_db_conformance/frogkit_db_conformance.dart';
import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_sqlite/frogkit_db_sqlite.dart';
import 'package:test/test.dart';

const _capabilities = DatabaseCapabilities(
  dialect: 'sqlite',
  positionalPlaceholder: PositionalPlaceholder.questionMark,
  transactionalDdl: true,
  returning: true,
  savepoints: true,
  lastInsertId: true,
);

void main() {
  runConformanceSuite(
    name: 'sqlite in-memory',
    capabilities: _capabilities,
    open: SqliteConnection.inMemory,
  );

  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('frogkit_conf_'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  runConformanceSuite(
    name: 'sqlite file',
    capabilities: _capabilities,
    open: () => SqliteConnection.open(
      '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.db',
    ),
  );
}
