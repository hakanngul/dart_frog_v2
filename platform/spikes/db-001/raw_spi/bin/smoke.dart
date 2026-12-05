// Minimal runnable for `dart compile exe`: insert + select on every DB whose
// env var is set, plus SQLite in memory.
import 'dart:io';

import 'package:raw_spi/mysql_adapter.dart';
import 'package:raw_spi/postgres_adapter.dart';
import 'package:raw_spi/spi.dart';
import 'package:raw_spi/sqlite_adapter.dart';

Future<void> main() async {
  final env = Platform.environment;
  final conns = <String, Future<DatabaseConnection> Function()>{
    'sqlite': () async => SqliteConnection.open(':memory:'),
    if (env['SPIKE_PG_URL'] != null)
      'postgres': () => PostgresConnection.open(env['SPIKE_PG_URL']!),
    if (env['SPIKE_MARIADB_URL'] != null)
      'mariadb': () => MysqlConnection.open(env['SPIKE_MARIADB_URL']!, 'mariadb'),
    if (env['SPIKE_MYSQL_URL'] != null)
      'mysql': () => MysqlConnection.open(env['SPIKE_MYSQL_URL']!, 'mysql'),
  };
  for (final e in conns.entries) {
    final db = await e.value();
    final ph = db.capabilities.positionalPlaceholder ==
            PositionalPlaceholder.dollarNumbered
        ? r'$1'
        : '?';
    await db.execute('DROP TABLE IF EXISTS smoke');
    await db.execute('CREATE TABLE smoke (n INTEGER)');
    await db.execute('INSERT INTO smoke (n) VALUES ($ph)', positional: [7]);
    final r = await db.execute('SELECT n FROM smoke');
    await db.execute('DROP TABLE smoke');
    await db.close();
    stdout.writeln('${e.key}: ${r.rows.single.valueAt(0)}');
  }
}
