import 'dart:io';

import 'package:frogkit_db_conformance/frogkit_db_conformance.dart';
import 'package:frogkit_db_sqlite/frogkit_db_sqlite.dart';
import 'package:test/test.dart';

void main() {
  runConformanceSuite(
    name: 'sqlite in-memory',
    capabilities: SqliteConnection.sqliteCapabilities,
    open: SqliteConnection.inMemory,
  );

  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('frogkit_conf_'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  runConformanceSuite(
    name: 'sqlite file',
    capabilities: SqliteConnection.sqliteCapabilities,
    open: () => SqliteConnection.open(
      '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.db',
    ),
  );
}
