import 'dart:math';
import 'dart:typed_data';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

/// What differs per dialect: column types and what a read returns (OQ2).
class _Dialect {
  const _Dialect({
    required this.autoId,
    required this.boolType,
    required this.timeType,
    required this.blobType,
    required this.readBool,
    required this.timeAsIso,
  });

  final String autoId;
  final String boolType;
  final String timeType;
  final String blobType;

  /// What `true` reads back as.
  final Object readBool;

  /// Whether a UTC `DateTime` reads back as its ISO-8601 string.
  final bool timeAsIso;
}

const _mysql = _Dialect(
  autoId: 'BIGINT AUTO_INCREMENT PRIMARY KEY',
  boolType: 'BOOLEAN',
  timeType: 'DATETIME(6)',
  blobType: 'BLOB',
  readBool: true,
  timeAsIso: false,
);

const _dialects = <String, _Dialect>{
  'postgres': _Dialect(
    autoId: 'BIGSERIAL PRIMARY KEY',
    boolType: 'BOOLEAN',
    timeType: 'TIMESTAMPTZ',
    blobType: 'BYTEA',
    readBool: true,
    timeAsIso: false,
  ),
  'mysql': _mysql,
  'mariadb': _mysql,
  // SQLite has no column types in results: int 0/1 and an ISO-8601 string.
  'sqlite': _Dialect(
    autoId: 'INTEGER PRIMARY KEY AUTOINCREMENT',
    boolType: 'BOOLEAN',
    timeType: 'TEXT',
    blobType: 'BLOB',
    readBool: 1,
    timeAsIso: true,
  ),
};

const _secret = 'secret-value-424242';
final _random = Random.secure();

/// Registers the conformance scenarios for one adapter under a group [name].
///
/// [capabilities] is what the adapter is expected to claim; every scenario
/// expectation that differs between databases is derived from it, and the
/// first scenario checks the claim against the opened connection.
void runConformanceSuite({
  required String name,
  required DatabaseCapabilities capabilities,
  required Future<DatabaseConnection> Function() open,
}) {
  final dialect = _dialects[capabilities.dialect]!;
  final questionMark =
      capabilities.positionalPlaceholder == PositionalPlaceholder.questionMark;
  String ph(int i) => questionMark ? '?' : '\$$i';

  group('conformance: $name', () {
    late DatabaseConnection db;
    late List<String> tables;
    var opened = false;

    /// A random-suffixed table name, dropped after the test.
    String table(String prefix) {
      final t = '${prefix}_${_random.nextInt(1 << 32).toRadixString(36)}';
      tables.add(t);
      return t;
    }

    Future<bool> exists(String t) async {
      try {
        await db.execute('SELECT count(*) FROM $t');
        return true;
      } on QueryException {
        return false;
      }
    }

    Future<Object?> count(String t) async =>
        (await db.execute('SELECT count(*) AS n FROM $t')).rows.single['n'];

    setUp(() async {
      tables = [];
      opened = false;
      db = await open();
      opened = true;
    });

    tearDown(() async {
      if (!opened) return;
      try {
        if (!db.isClosed) {
          for (final t in tables.reversed) {
            await db.execute('DROP TABLE IF EXISTS $t');
          }
        }
      } finally {
        await db.close();
      }
    });

    test('claims the expected capabilities', () {
      final c = db.capabilities;
      expect(c.dialect, capabilities.dialect);
      expect(c.positionalPlaceholder, capabilities.positionalPlaceholder);
      expect(c.transactionalDdl, capabilities.transactionalDdl);
      expect(c.returning, capabilities.returning);
      expect(c.savepoints, capabilities.savepoints);
      expect(c.lastInsertId, capabilities.lastInsertId);
      expect(c.concurrentWriters, capabilities.concurrentWriters);
    });

    test('CRUD with named and positional binding', () async {
      final t = table('crud');
      await db.execute('CREATE TABLE $t (id ${dialect.autoId}, s VARCHAR(50))');
      final insert = await db.execute(
        'INSERT INTO $t (s) VALUES (@s)',
        named: {'s': 'a'},
      );
      expect(insert.affectedRows, 1);
      expect(insert.lastInsertId, capabilities.lastInsertId ? isNotNull : null);
      await db.execute(
        'INSERT INTO $t (s) VALUES (${ph(1)})',
        positional: ['b'],
      );
      final update = await db.execute(
        'UPDATE $t SET s = @s WHERE s = @old',
        named: {'s': 'c', 'old': 'a'},
      );
      expect(update.affectedRows, 1);
      final rows = await db.execute(
        'SELECT s FROM $t WHERE s <> ${ph(1)} ORDER BY id',
        positional: ['zzz'],
      );
      expect(rows.columns, ['s']);
      expect(rows.rows.map((r) => r['s']), ['c', 'b']);
      final delete = await db.execute('DELETE FROM $t');
      expect(delete.affectedRows, 2);
      expect(await count(t), 0);
    });

    test('UPDATE ... RETURNING follows the returning capability', () async {
      final t = table('ret');
      await db.execute('CREATE TABLE $t (id ${dialect.autoId}, s VARCHAR(50))');
      await db.execute('INSERT INTO $t (s) VALUES (@s)', named: {'s': 'x'});
      final withReturning = isA<QueryResult>()
          .having((r) => r.rows.single['s'], 'row s', 'y')
          .having((r) => r.rows.single['id'], 'row id', isNotNull);
      final matcher = [
        throwsA(isA<QueryException>()),
        completion(withReturning),
      ];
      await expectLater(
        db.execute('UPDATE $t SET s = @s RETURNING id, s', named: {'s': 'y'}),
        matcher[capabilities.returning ? 1 : 0],
      );
    });

    test('positional and named together throw ArgumentError', () async {
      await expectLater(
        Future<Object?>.sync(
          () => db.execute('SELECT 1', positional: [1], named: {'a': 1}),
        ),
        throwsArgumentError,
      );
    });

    test('type round-trip', () async {
      final t = table('types');
      await db.execute(
        'CREATE TABLE $t (id ${dialect.autoId}, n BIGINT, d DOUBLE PRECISION, '
        's VARCHAR(50), b ${dialect.blobType}, ts ${dialect.timeType}, '
        'f ${dialect.boolType})',
      );
      final time = DateTime.utc(2024, 1, 2, 3, 4, 5, 123);
      final blob = Uint8List.fromList([0, 1, 2, 255]);
      await db.execute(
        'INSERT INTO $t (n, d, s, b, ts, f) '
        'VALUES (@n, @d, @s, @b, @ts, @f)',
        named: {
          'n': 1 << 40,
          'd': 1.5,
          's': 'héllo',
          'b': blob,
          'ts': time,
          'f': true,
        },
      );
      await db.execute(
        'INSERT INTO $t (n, d, s, b, ts, f) '
        'VALUES (@n, @d, @s, @b, @ts, @f)',
        named: {
          'n': null,
          'd': null,
          's': null,
          'b': null,
          'ts': null,
          'f': null,
        },
      );
      final rows = (await db.execute(
        'SELECT * FROM $t WHERE id > ${ph(1)} ORDER BY id',
        positional: [0],
      )).rows;
      expect(rows[0]['n'], 1 << 40);
      expect(rows[0]['d'], 1.5);
      expect(rows[0]['s'], 'héllo');
      expect(rows[0]['b'], blob);
      expect(rows[0]['ts'], dialect.timeAsIso ? time.toIso8601String() : time);
      expect(rows[0]['f'], dialect.readBool);
      for (final c in ['n', 'd', 's', 'b', 'ts', 'f']) {
        expect(rows[1][c], isNull, reason: c);
      }
    });

    test('commit and rollback', () async {
      final t = table('tx');
      await db.execute('CREATE TABLE $t (id INTEGER PRIMARY KEY)');
      await db.transaction((tx) async {
        await tx.execute('INSERT INTO $t (id) VALUES (1)');
      });
      await expectLater(
        db.transaction((tx) async {
          await tx.execute('INSERT INTO $t (id) VALUES (2)');
          throw StateError('abort');
        }),
        throwsStateError,
      );
      expect(await count(t), 1);
    });

    test('savepoint rollback keeps the outer transaction', () async {
      final t = table('sp');
      await db.execute('CREATE TABLE $t (id INTEGER PRIMARY KEY)');
      await db.transaction((tx) async {
        await tx.execute('INSERT INTO $t (id) VALUES (1)');
        await expectLater(
          tx.savepoint((sp) async {
            await sp.execute('INSERT INTO $t (id) VALUES (2)');
            throw StateError('abort');
          }),
          throwsStateError,
        );
      });
      expect(
        (await db.execute('SELECT id FROM $t')).rows.map((r) => r['id']),
        [1],
      );
    });

    test('DDL in a rolled-back transaction follows transactionalDdl', () async {
      final t = table('ddl');
      await expectLater(
        db.transaction((tx) async {
          await tx.execute('CREATE TABLE $t (id INTEGER PRIMARY KEY)');
          throw StateError('abort');
        }),
        throwsStateError,
      );
      expect(await exists(t), !capabilities.transactionalDdl);
    });

    group('constraint violations', () {
      Future<ConstraintViolationException> violation(
        String sql, {
        List<Object?> positional = const [],
      }) async {
        Object? thrown;
        try {
          await db.execute(sql, positional: positional);
        } on Object catch (e) {
          thrown = e;
        }
        expect(thrown, isA<ConstraintViolationException>());
        return thrown! as ConstraintViolationException;
      }

      void kind(
        String label,
        ConstraintKind expected,
        Future<String> Function() run,
      ) {
        test(label, () async {
          final sql = await run();
          final e = await violation(sql, positional: [_secret]);
          expect(e.kind, expected);
          expect(e.message, isNot(contains(_secret)));
          expect(e.toString(), isNot(contains(_secret)));
        });
      }

      kind('unique', ConstraintKind.unique, () async {
        final t = table('uq');
        await db.execute('CREATE TABLE $t (u VARCHAR(50) UNIQUE)');
        await db.execute(
          'INSERT INTO $t (u) VALUES (${ph(1)})',
          positional: [_secret],
        );
        return 'INSERT INTO $t (u) VALUES (${ph(1)})';
      });

      kind('not null', ConstraintKind.notNull, () async {
        final t = table('nn');
        await db.execute(
          'CREATE TABLE $t (a VARCHAR(50) NOT NULL, b VARCHAR(50))',
        );
        return 'INSERT INTO $t (a, b) VALUES (NULL, ${ph(1)})';
      });

      kind('foreign key', ConstraintKind.foreignKey, () async {
        final parent = table('fkp');
        final child = table('fkc');
        await db.execute('CREATE TABLE $parent (id VARCHAR(50) PRIMARY KEY)');
        await db.execute(
          'CREATE TABLE $child (pid VARCHAR(50), '
          'FOREIGN KEY (pid) REFERENCES $parent (id))',
        );
        return 'INSERT INTO $child (pid) VALUES (${ph(1)})';
      });

      kind('check', ConstraintKind.check, () async {
        final t = table('ck');
        await db.execute(
          "CREATE TABLE $t (s VARCHAR(50), CHECK (s <> '$_secret'))",
        );
        return 'INSERT INTO $t (s) VALUES (${ph(1)})';
      });
    });

    test('syntax error throws QueryException', () async {
      await expectLater(
        db.execute('SELEC nothing'),
        throwsA(isA<QueryException>()),
      );
    });

    test('close is idempotent and execute after close throws', () async {
      await db.close();
      await db.close();
      expect(db.isClosed, isTrue);
      await expectLater(
        db.execute('SELECT 1'),
        throwsA(isA<ConnectionException>()),
      );
    });
  });
}
