// DB-001 approach B: ormed. Scenarios S1-S6 on PG, MariaDB, MySQL, SQLite.
// Codegen-free ("direct") mode: SchemaBuilder, table(), queryRaw, transaction.
import 'dart:io';
import 'dart:typed_data';

import 'package:ormed/ormed.dart';
import 'package:ormed_mysql/ormed_mysql.dart';
import 'package:ormed_postgres/ormed_postgres.dart';
import 'package:ormed_sqlite/ormed_sqlite.dart';
import 'package:test/test.dart';

void note(String s) => print('NOTE $s');

String describe(Object e) {
  final b = StringBuffer('${e.runtimeType}: $e');
  if (e is OrmException && e.cause != null) {
    b.write(' | cause ${e.cause.runtimeType}: ${e.cause}');
  }
  return b.toString();
}

class Target {
  Target(this.name, this.envVar, this.connect, {this.url});
  final String name;
  final String? envVar;
  final String? url;
  final Future<OrmDatabase> Function() connect;
  bool get isSqlite => name.startsWith('sqlite');
  bool get isMysqlFamily => name == 'mariadb' || name == 'mysql';
}

Future<OrmDatabase> Function() mysqlConnect(String? url) => () {
  final u = Uri.parse(url!);
  return MySqlDatabase.connect(
    host: u.host,
    port: u.port,
    database: u.path.substring(1),
    username: u.userInfo.split(':')[0],
    password: u.userInfo.split(':')[1],
    secure: true, // mysql:8.4 caching_sha2_password needs TLS in this client
  );
};

final dbDir = Directory.systemTemp.createTempSync('ormed_spike');

List<Target> targets() {
  final env = Platform.environment;
  final pg = env['SPIKE_PG_URL'];
  final maria = env['SPIKE_MARIADB_URL'];
  final my = env['SPIKE_MYSQL_URL'];
  return [
    Target('sqlite', null, () => SqliteDatabase.connect(path: '${dbDir.path}/s.db')),
    Target('sqlite-memory', null, () => SqliteDatabase.connect(path: ':memory:')),
    Target('postgres', 'SPIKE_PG_URL', () {
      final u = Uri.parse(pg!);
      return PostgresDatabase.connect(
        host: u.host,
        port: u.port,
        database: u.path.substring(1),
        username: u.userInfo.split(':')[0],
        password: u.userInfo.split(':')[1],
      );
    }, url: pg),
    Target('mariadb', 'SPIKE_MARIADB_URL', mysqlConnect(maria), url: maria),
    Target('mysql', 'SPIKE_MYSQL_URL', mysqlConnect(my), url: my),
  ];
}

void createItems(SchemaBuilder s) => s.create('items', (t) {
  t.id();
  t.string('name').unique();
  t.integer('qty').nullable();
  t.double('price').nullable();
  t.boolean('active').nullable();
  t.timestamp('created_at').nullable();
  t.binary('payload').nullable();
});

class CreateScratch extends Migration {
  const CreateScratch();
  @override
  void up(SchemaBuilder schema) => schema.create('scratch', (t) {
    t.id();
    t.string('label');
  });
  @override
  void down(SchemaBuilder schema) => schema.drop('scratch');
}

void main() {
  for (final t in targets()) {
    final missing = t.envVar != null && (t.url == null || t.url!.isEmpty);
    group(t.name, skip: missing ? 'set ${t.envVar}' : null, () {
      late OrmDatabase db;

      Future<bool> tableExists(String name) async {
        try {
          await db.queryRaw('SELECT COUNT(*) AS c FROM $name');
          return true;
        } catch (_) {
          return false;
        }
      }

      Future<int> count() async => await db.table('items').count();
      // ad-hoc tables need a declared PK for delete() and typed values
      Query<AdHocRow> items() => db.table('items', columns: [
        const AdHocColumn(name: 'id', isPrimaryKey: true),
        const AdHocColumn(name: 'payload', dartType: 'Uint8List'),
      ]);

      setUp(() async {
        db = await t.connect();
        await db.executeSchema((s) {
          s.drop('items', ifExists: true);
          s.drop('scratch', ifExists: true);
          s.drop('orm_migrations', ifExists: true);
        });
        if (t.name == 'sqlite-memory') return;
      });
      tearDown(() async => db.close());

      // ---- S1 ----
      test('S1 DDL', () async {
        await db.executeSchema(createItems);
        expect(await tableExists('items'), isTrue);
        expect(await count(), 0);
      });

      // ---- S2 ----
      test('S2 CRUD', () async {
        await db.executeSchema(createItems);
        final ids = <int>[];
        for (final n in ['a', 'b', 'c']) {
          final row = await db.table('items').create({'name': n, 'qty': 1});
          ids.add(row['id'] as int);
        }
        expect(ids.toSet().length, 3);
        final found = await db.table('items').where('id', ids[1]).first();
        expect(found!['name'], 'b');
        final n = await db.table('items').where('id', ids[1]).update({'qty': 42});
        expect(n, 1);
        expect((await db.table('items').where('id', ids[1]).first())!['qty'], 42);
        expect(
          await db
              .table('items', columns: [const AdHocColumn(name: 'id', isPrimaryKey: true)])
              .where('id', ids[2])
              .delete(),
          1,
        );
        expect(await count(), 2);
      });

      // ---- S3 ----
      test('S3a positional binding', () async {
        await db.executeSchema(createItems);
        await db.executeRaw('INSERT INTO items (name, qty) VALUES (?, ?)', ['p', 7]);
        final rows = await db.queryRaw('SELECT qty FROM items WHERE name = ? AND qty = ?', ['p', 7]);
        expect(rows.single['qty'], 7);
      });

      test('S3b named binding', () async {
        await db.executeSchema(createItems);
        await db.executeRaw('INSERT INTO items (name, qty) VALUES (?, ?)', ['n', 7]);
        // raw API takes List only; try the :name form with a list and a map.
        final rows = await db.queryRaw(
          'SELECT qty FROM items WHERE name = :name AND qty = :qty',
          ['n', 7],
        );
        expect(rows.single['qty'], 7);
      });

      test('S3c value round-trip', () async {
        await db.executeSchema(createItems);
        final ts = DateTime.utc(2026, 12, 5, 13, 14, 15, 120);
        const name = "O'Reilly \"q\" çğüşı 日本語 🐸";
        await db.executeRaw(
          'INSERT INTO items (name, qty, price, active, created_at) VALUES (?, ?, ?, ?, ?)',
          [name, 123456789, 3.14159, true, ts],
        );
        await db.executeRaw(
          'INSERT INTO items (name, qty, price, active, created_at) VALUES (?, ?, ?, ?, ?)',
          ['nulls', null, null, null, null],
        );
        final r = (await db.queryRaw('SELECT * FROM items WHERE name = ?', [name])).single;
        expect(r['name'], name);
        expect(r['qty'], 123456789);
        expect(r['price'], 3.14159);
        note('${t.name} bool->${r['active'].runtimeType}:${r['active']}');
        expect(r['active'], t.isSqlite ? 1 : true); // sqlite returns int, not bool
        final got = r['created_at'];
        note('${t.name} ts->${got.runtimeType}:$got');
        expect(got, isA<DateTime>());
        expect((got as DateTime).toUtc(), ts);
        note('${t.name} ts isUtc=${got.isUtc}');
        final n = (await db.queryRaw('SELECT * FROM items WHERE name = ?', ['nulls'])).single;
        expect(
          [n['qty'], n['price'], n['active'], n['created_at']],
          everyElement(isNull),
        );
      });

      test('S3e bytes round-trip (typed ad-hoc column)', () async {
        await db.executeSchema(createItems);
        final bytes = Uint8List.fromList([0, 1, 2, 255, 128]);
        if (t.isMysqlFamily) {
          // typed ad-hoc path has no Uint8List codec on mysql; raw binds fine
          await db.executeRaw('INSERT INTO items (name, payload) VALUES (?, ?)', ['b', bytes]);
        } else {
          await items().create({'name': 'b', 'payload': bytes});
        }
        final r = (await db.queryRaw("SELECT payload FROM items WHERE name = 'b'")).single;
        note('${t.name} bytes->${r['payload'].runtimeType} ${r['payload']}');
        expect(Uint8List.fromList((r['payload'] as List).cast<int>()), bytes);
      });

      test('S3d injection string stored literally', () async {
        await db.executeSchema(createItems);
        const evil = "'; DROP TABLE items; --";
        await db.executeRaw('INSERT INTO items (name) VALUES (?)', [evil]);
        expect((await db.queryRaw('SELECT name FROM items')).single['name'], evil);
        expect(await tableExists('items'), isTrue);
      });

      // ---- S4 ----
      test('S4a commit visible', () async {
        await db.executeSchema(createItems);
        await db.transaction(() async {
          await db.table('items').create({'name': 'tx'});
        });
        expect(await count(), 1);
      });

      test('S4b exception rolls back', () async {
        await db.executeSchema(createItems);
        await expectLater(
          db.transaction(() async {
            await db.table('items').create({'name': 'tx'});
            throw StateError('boom');
          }),
          throwsStateError,
        );
        expect(await count(), 0);
      });

      test('S4c nested savepoint rolls back inner only', () async {
        await db.executeSchema(createItems);
        await db.transaction(() async {
          await db.table('items').create({'name': 'outer'});
          try {
            await db.transaction(() async {
              await db.table('items').create({'name': 'inner'});
              throw StateError('inner boom');
            });
          } on StateError {
            // swallowed: outer continues
          }
        });
        final names = (await db.queryRaw('SELECT name FROM items')).map((r) => r['name']);
        expect(names, ['outer']);
      });

      // ---- S5 ----
      test('S5a DDL inside rolled-back transaction', () async {
        try {
          await db.transaction(() async {
            await db.executeSchema(
              (s) => s.create('scratch', (t) {
                t.id();
                t.string('label');
              }),
            );
            throw StateError('rollback me');
          });
        } on StateError {
          // expected
        }
        final exists = await tableExists('scratch');
        note('${t.name} DDL-in-tx table still exists after rollback: $exists');
        // Spike records either outcome; failure only if the call itself breaks.
      });

      test('S5b migration up and down', () async {
        final entries = [
          MigrationEntry.named('m_20261205000000_create_scratch', const CreateScratch()),
        ];
        final up = await db.migrate(entries);
        expect(up.actions, hasLength(1));
        expect(await tableExists('scratch'), isTrue);
        final runner = MigrationRunner(
          schemaDriver: db.driver as SchemaDriver,
          ledger: SqlMigrationLedger(db.driver, tableName: 'orm_migrations'),
          migrations: MigrationEntry.buildDescriptors(entries),
        );
        final down = await runner.rollback();
        expect(down.actions, hasLength(1));
        expect(await tableExists('scratch'), isFalse);
      });

      // ---- S6 ----
      Future<void> recordError(String label, Future<Object?> Function() f) async {
        try {
          await f();
        } catch (e) {
          note('${t.name} $label => ${describe(e)}');
          return;
        }
        fail('$label did not throw');
      }

      test('S6a unique violation', () async {
        await db.executeSchema(createItems);
        await db.executeRaw('INSERT INTO items (name) VALUES (?)', ['dup']);
        await recordError('unique', () => db.executeRaw('INSERT INTO items (name) VALUES (?)', ['dup']));
      });

      test('S6b not null violation', () async {
        await db.executeSchema(createItems);
        await recordError('notnull', () => db.executeRaw('INSERT INTO items (name) VALUES (?)', [null]));
      });

      test('S6c syntax error', () async {
        await recordError('syntax', () => db.queryRaw('SELEKT 1'));
      });

      test('S6d connection refused', () async {
        if (t.isSqlite) {
          markTestSkipped('sqlite has no network connection');
          return;
        }
        await recordError('refused', () async {
          final bad = t.name == 'postgres'
              ? await PostgresDatabase.connect(port: 1, database: 'spike', username: 'spike', password: 'spike', host: 'localhost')
              : await MySqlDatabase.connect(port: 1, host: '127.0.0.1', database: 'spike', username: 'spike', password: 'spike');
          await bad.queryRaw('SELECT 1');
        });
      });
    });
  }
}
