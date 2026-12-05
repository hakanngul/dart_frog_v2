import 'dart:io';
import 'dart:typed_data';

import 'package:raw_spi/mysql_adapter.dart';
import 'package:raw_spi/postgres_adapter.dart';
import 'package:raw_spi/spi.dart';
import 'package:raw_spi/sqlite_adapter.dart';
import 'package:test/test.dart';

const _ddlPg = '''
CREATE TABLE items (
  id BIGSERIAL PRIMARY KEY, name TEXT NOT NULL UNIQUE, qty INTEGER,
  price DOUBLE PRECISION, active BOOLEAN, created_at TIMESTAMPTZ,
  payload BYTEA)''';
const _ddlMysql = '''
CREATE TABLE items (
  id BIGINT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(190) NOT NULL UNIQUE,
  qty INT, price DOUBLE, active BOOLEAN, created_at DATETIME(6),
  payload BLOB)''';
const _ddlSqlite = '''
CREATE TABLE items (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE,
  qty INTEGER, price REAL, active INTEGER, created_at TEXT, payload BLOB)''';

// Read-back normalisation: drivers return bool/DateTime/bytes differently.
bool asBool(Object? v) => v is bool ? v : v == 1;
DateTime asUtc(Object? v) {
  final d = v is DateTime ? v : DateTime.parse(v! as String);
  return d.isUtc
      ? d
      : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second,
          d.millisecond, d.microsecond);
}

Uint8List asBytes(Object? v) =>
    v is Uint8List ? v : Uint8List.fromList((v! as List).cast<int>());

void defineScenarios({
  required String label,
  required String? skipReason,
  required String ddl,
  required Future<DatabaseConnection> Function() open,
  required Future<DatabaseConnection> Function() openRefused,
}) {
  group(label, skip: skipReason, () {
    late DatabaseConnection db;
    late String ph1, ph2, ph3, ph4, ph5, ph6;
    late List<String> ph;

    setUp(() async {
      db = await open();
      ph = db.capabilities.positionalPlaceholder ==
              PositionalPlaceholder.dollarNumbered
          ? [for (var i = 1; i <= 7; i++) '\$$i']
          : List.filled(7, '?');
      [ph1, ph2, ph3, ph4, ph5, ph6, _] = ph;
      await db.execute('DROP TABLE IF EXISTS items');
      await db.execute('DROP TABLE IF EXISTS tmp_s5');
    });
    tearDown(() async {
      await db.execute('DROP TABLE IF EXISTS items');
      await db.execute('DROP TABLE IF EXISTS tmp_s5');
      await db.close();
    });

    Future<Object> insertName(QueryExecutor e, String name, int qty) async {
      final r = await e.execute(
        'INSERT INTO items (name, qty) VALUES ($ph1, $ph2)'
        '${db.capabilities.returning ? ' RETURNING id' : ''}',
        positional: [name, qty],
      );
      return db.capabilities.returning
          ? r.rows.single['id']!
          : r.lastInsertId!;
    }

    Future<int> count([QueryExecutor? e]) async =>
        ((await (e ?? db).execute('SELECT COUNT(*) AS c FROM items'))
                .rows
                .single
                .valueAt(0) as num)
            .toInt();

    test('S1 DDL', () async {
      await db.execute(ddl);
      expect(await count(), 0);
      final r = await db.execute('SELECT * FROM items');
      expect(r.columns,
          ['id', 'name', 'qty', 'price', 'active', 'created_at', 'payload']);
    });

    test('S2 CRUD', () async {
      await db.execute(ddl);
      final ids = [
        await insertName(db, 'a', 1),
        await insertName(db, 'b', 2),
        await insertName(db, 'c', 3),
      ];
      expect(ids.toSet().length, 3);
      final sel = await db.execute(
        'SELECT name, qty FROM items WHERE id = $ph1',
        positional: [ids[1]],
      );
      expect(sel.rows.single['name'], 'b');
      final upd = await db.execute(
        'UPDATE items SET qty = $ph1 WHERE id = $ph2',
        positional: [20, ids[1]],
      );
      expect(upd.affectedRows, 1);
      expect(
        (await db.execute('SELECT qty FROM items WHERE id = $ph1',
                positional: [ids[1]]))
            .rows
            .single['qty'],
        20,
      );
      final del = await db.execute('DELETE FROM items WHERE id = $ph1',
          positional: [ids[0]]);
      expect(del.affectedRows, 1);
      expect(await count(), 2);
    });

    test('S3 binding', () async {
      await db.execute(ddl);
      final created = DateTime.utc(2024, 2, 29, 13, 45, 59, 123, 456);
      final bytes = Uint8List.fromList([0, 1, 2, 255, 128]);
      const text = 'O\'Brien "q" ñ 日本語 \u{1F438}';
      // positional
      await db.execute(
        'INSERT INTO items (name, qty, price, active, created_at, payload) '
        'VALUES ($ph1, $ph2, $ph3, $ph4, $ph5, $ph6)',
        positional: [text, 42, 3.14159, true, created, bytes],
      );
      // named (portable @name), nulls
      await db.execute(
        'INSERT INTO items (name, qty, price, active, created_at, payload) '
        'VALUES (@name, @qty, @price, @active, @created, @payload)',
        named: {
          'name': 'nulls',
          'qty': null,
          'price': null,
          'active': false,
          'created': null,
          'payload': null,
        },
      );
      // injection string stored literally
      const evil = "'; DROP TABLE items; --";
      await db.execute('INSERT INTO items (name) VALUES (@n)',
          named: {'n': evil});

      final a = (await db.execute('SELECT * FROM items WHERE name = $ph1',
              positional: [text]))
          .rows
          .single;
      expect(a['name'], text);
      expect(a['qty'], 42);
      expect(a['price'], 3.14159);
      expect(asBool(a['active']), isTrue);
      expect(asUtc(a['created_at']), created);
      expect(asBytes(a['payload']), bytes);

      final n = (await db.execute('SELECT * FROM items WHERE name = @n',
              named: {'n': 'nulls'}))
          .rows
          .single;
      expect(n['qty'], isNull);
      expect(n['price'], isNull);
      expect(asBool(n['active']), isFalse);
      expect(n['created_at'], isNull);
      expect(n['payload'], isNull);

      final e = (await db.execute('SELECT name FROM items WHERE name = $ph1',
              positional: [evil]))
          .rows
          .single;
      expect(e['name'], evil);
      expect(await count(), 3); // table still there
    });

    test('S4 transaction', () async {
      await db.execute(ddl);
      // commit visible
      await db.transaction((tx) async {
        await insertName(tx, 'committed', 1);
      });
      expect(await count(), 1);
      // exception rolls back
      await expectLater(
        db.transaction((tx) async {
          await insertName(tx, 'rolled-back', 2);
          throw StateError('boom');
        }),
        throwsStateError,
      );
      expect(await count(), 1);
      // savepoint rolls back only the inner part
      await db.transaction((tx) async {
        await insertName(tx, 'outer', 3);
        await expectLater(
          tx.savepoint((sp) async {
            await insertName(sp, 'inner', 4);
            throw StateError('inner boom');
          }),
          throwsStateError,
        );
      });
      final names = (await db.execute('SELECT name FROM items ORDER BY name'))
          .rows
          .map((r) => r['name'])
          .toList();
      expect(names, ['committed', 'outer']);
    });

    test('S5 DDL in transaction', () async {
      await expectLater(
        db.transaction((tx) async {
          await tx.execute('CREATE TABLE tmp_s5 (id INTEGER)');
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      var exists = true;
      try {
        await db.execute('SELECT COUNT(*) FROM tmp_s5');
      } on QueryException {
        exists = false;
      }
      // ignore: avoid_print
      print('S5 RESULT $label: table exists after rollback = $exists '
          '(transactionalDdl=${db.capabilities.transactionalDdl})');
      expect(exists, !db.capabilities.transactionalDdl);
    });

    test('S6 error mapping', () async {
      await db.execute(ddl);
      await insertName(db, 'dup', 1);

      Future<DatabaseException> catchIt(String sql, [List<Object?> p = const []]) async {
        try {
          await db.execute(sql, positional: p);
        } on DatabaseException catch (e) {
          return e;
        }
        fail('expected DatabaseException for: $sql');
      }

      final uq = await catchIt(
          'INSERT INTO items (name) VALUES ($ph1)', ['dup']);
      final nn = await catchIt(
          'INSERT INTO items (name) VALUES ($ph1)', [null]);
      final sx = await catchIt('SELEC nonsense FROM');
      DatabaseException? cr;
      try {
        await (await openRefused()).close();
      } on DatabaseException catch (e) {
        cr = e;
      }
      // ignore: avoid_print
      print('S6 RESULT $label: unique=${uq.runtimeType}/${uq.code} '
          'notNull=${nn.runtimeType}/${nn.code} '
          'syntax=${sx.runtimeType}/${sx.code} '
          'refused=${cr.runtimeType}/${cr?.code} '
          '(${cr?.cause.runtimeType})');
      expect(uq, isA<ConstraintViolationException>());
      expect((uq as ConstraintViolationException).kind, ConstraintKind.unique);
      expect(nn, isA<ConstraintViolationException>());
      expect((nn as ConstraintViolationException).kind, ConstraintKind.notNull);
      expect(sx, isA<QueryException>());
      expect(cr, isA<ConnectionException>());
      expect(uq.code, isNotNull);
      expect(sx.code, isNotNull);
    });
  });
}

void main() {
  final pgUrl = Platform.environment['SPIKE_PG_URL'];
  final mariaUrl = Platform.environment['SPIKE_MARIADB_URL'];
  final mysqlUrl = Platform.environment['SPIKE_MYSQL_URL'];

  defineScenarios(
    label: 'postgres',
    skipReason: pgUrl == null ? 'SPIKE_PG_URL not set' : null,
    ddl: _ddlPg,
    open: () => PostgresConnection.open(pgUrl!),
    openRefused: () => PostgresConnection.open(
        'postgres://spike:spike@localhost:1/spike'),
  );
  defineScenarios(
    label: 'mariadb',
    skipReason: mariaUrl == null ? 'SPIKE_MARIADB_URL not set' : null,
    ddl: _ddlMysql,
    open: () => MysqlConnection.open(mariaUrl!, 'mariadb'),
    openRefused: () => MysqlConnection.open(
        'mysql://spike:spike@localhost:1/spike', 'mariadb'),
  );
  defineScenarios(
    label: 'mysql',
    skipReason: mysqlUrl == null ? 'SPIKE_MYSQL_URL not set' : null,
    ddl: _ddlMysql,
    open: () => MysqlConnection.open(mysqlUrl!, 'mysql'),
    openRefused: () => MysqlConnection.open(
        'mysql://spike:spike@localhost:1/spike', 'mysql'),
  );
  final dir = Directory.systemTemp.createTempSync('spike_sqlite_');
  tearDownAll(() => dir.deleteSync(recursive: true));
  for (final file in [true, false]) {
    defineScenarios(
      label: file ? 'sqlite-file' : 'sqlite-memory',
      skipReason: null,
      ddl: _ddlSqlite,
      open: () async =>
          SqliteConnection.open(file ? '${dir.path}/s.db' : ':memory:'),
      openRefused: () async =>
          SqliteConnection.open('/nonexistent-dir/x/s.db'),
    );
  }
}
