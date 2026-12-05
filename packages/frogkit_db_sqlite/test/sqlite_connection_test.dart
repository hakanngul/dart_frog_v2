import 'dart:io';
import 'dart:typed_data';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_sqlite/frogkit_db_sqlite.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('frogkit_sqlite_'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  var counter = 0;
  String newPath() => '${dir.path}/db_${counter++}.sqlite';

  final variants = <String, Future<SqliteConnection> Function()>{
    'in-memory': SqliteConnection.inMemory,
    'file': () => SqliteConnection.open(newPath()),
  };

  for (final MapEntry(key: name, value: open) in variants.entries) {
    group(name, () {
      late SqliteConnection db;
      setUp(() async {
        db = await open();
        await db.execute(
          'CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE, '
          'n INTEGER CHECK (n IS NULL OR n >= 0))',
        );
      });
      tearDown(() => db.close());

      test('CRUD with @name and ?, RETURNING, counters', () async {
        final ins = await db.execute(
          'INSERT INTO t (name, n) VALUES (@name, @n)',
          named: {'name': 'a', 'n': 1},
        );
        expect(ins.affectedRows, 1);
        expect(ins.lastInsertId, 1);
        final ret = await db.execute(
          'INSERT INTO t (name) VALUES (?) RETURNING id, name',
          positional: ['b'],
        );
        expect(ret.rows.single.toMap(), {'id': 2, 'name': 'b'});
        final sel = await db.execute(
          'SELECT * FROM t WHERE name = @name',
          named: {'name': 'a'},
        );
        expect(sel.rows.single['n'], 1);
        expect(sel.affectedRows, 0);
        expect(sel.lastInsertId, isNull);
        final upd = await db.execute('UPDATE t SET n = 5');
        expect(upd.affectedRows, 2);
        final none = await db.execute('DELETE FROM t WHERE id = 99');
        expect(none.affectedRows, 0);
        expect(none.lastInsertId, isNull);
        final ddl = await db.execute('CREATE TABLE u (x)');
        expect(ddl.affectedRows, 0);
        expect(ddl.lastInsertId, isNull);
      });

      test('values: bool, DateTime, blob, null round trip as stored', () async {
        final at = DateTime.utc(2026, 12, 5, 1, 2, 3);
        await db.execute(
          'INSERT INTO t (name, n) VALUES (@a, @b)',
          named: {'a': 'x', 'b': true},
        );
        await db.execute('CREATE TABLE v (d, b, z)');
        await db.execute(
          'INSERT INTO v VALUES (?, ?, ?)',
          positional: [
            at,
            Uint8List.fromList([1, 2]),
            null,
          ],
        );
        final r = (await db.execute('SELECT * FROM v')).rows.single;
        expect(r['d'], at.toIso8601String());
        expect(r['b'], Uint8List.fromList([1, 2]));
        expect(r['z'], isNull);
        final n = await db.execute('SELECT n FROM t');
        expect(n.rows.single['n'], 1);
      });

      test('transactions, savepoints and DDL rollback', () async {
        await db.transaction((tx) async {
          await tx.execute(
            'INSERT INTO t (name) VALUES (?)',
            positional: ['c'],
          );
        });
        await expectLater(
          db.transaction((tx) async {
            await tx.execute(
              'INSERT INTO t (name) VALUES (?)',
              positional: ['d'],
            );
            await tx.execute('CREATE TABLE gone (x)');
            throw StateError('boom');
          }),
          throwsStateError,
        );
        await db.transaction((tx) async {
          await tx.execute(
            'INSERT INTO t (name) VALUES (?)',
            positional: ['e'],
          );
          await expectLater(
            tx.savepoint((sp) async {
              await sp.execute(
                'INSERT INTO t (name) VALUES (?)',
                positional: ['f'],
              );
              throw StateError('boom');
            }),
            throwsStateError,
          );
        });
        final names = (await db.execute(
          'SELECT name FROM t ORDER BY name',
        )).rows.map((r) => r['name']).toList();
        expect(names, ['c', 'e']);
        final gone = await db.execute(
          "SELECT name FROM sqlite_master WHERE name = 'gone'",
        );
        expect(gone.isEmpty, isTrue);
      });

      test(
        'COMMIT after an earlier rollback throws, session stays usable',
        () async {
          await db.execute(
            'INSERT INTO t (name) VALUES (?)',
            positional: ['a'],
          );
          await expectLater(
            db.transaction((tx) async {
              await tx.execute(
                'INSERT INTO t (name) VALUES (?)',
                positional: ['z'],
              );
              try {
                await tx.execute(
                  'INSERT OR ROLLBACK INTO t (name) VALUES (?)',
                  positional: ['a'],
                );
              } on ConstraintViolationException {
                // swallowed: SQLite already rolled the transaction back.
              }
            }),
            throwsA(
              isA<TransactionException>().having(
                (e) => e.message,
                'message',
                contains('rolled back'),
              ),
            ),
          );
          final r = await db.execute('SELECT count(*) AS c FROM t');
          expect(r.rows.single['c'], 1);
          await db.transaction((tx) => tx.execute('SELECT 1'));
        },
      );

      test('after an auto-rollback nothing autocommits', () async {
        await db.execute('INSERT INTO t (name) VALUES (?)', positional: ['a']);
        await expectLater(
          db.transaction((tx) async {
            try {
              await tx.execute(
                'INSERT OR ROLLBACK INTO t (name) VALUES (?)',
                positional: ['a'],
              );
            } on ConstraintViolationException {
              // swallowed
            }
            await tx.execute(
              'INSERT INTO t (name) VALUES (?)',
              positional: ['late'],
            );
          }),
          throwsA(
            isA<TransactionException>().having(
              (e) => e.retryable,
              'retryable',
              isFalse,
            ),
          ),
        );
        final names = (await db.execute('SELECT name FROM t')).rows;
        expect(names.single['name'], 'a');
        await db.transaction((tx) => tx.execute('SELECT 1'));
      });

      test(
        'auto-rollback inside a savepoint keeps the session usable',
        () async {
          await db.execute(
            'INSERT INTO t (name) VALUES (?)',
            positional: ['a'],
          );
          await expectLater(
            db.transaction(
              (tx) => tx.savepoint((sp) async {
                try {
                  await sp.execute(
                    'INSERT OR ROLLBACK INTO t (name) VALUES (?)',
                    positional: ['a'],
                  );
                } on ConstraintViolationException {
                  // swallowed
                }
                await sp.execute('SELECT 1');
              }),
            ),
            throwsA(isA<TransactionException>()),
          );
          await db.execute(
            'INSERT INTO t (name) VALUES (?)',
            positional: ['b'],
          );
          expect(
            (await db.execute('SELECT count(*) AS c FROM t')).rows.single['c'],
            2,
          );
        },
      );

      test('multi-statement SQL is rejected', () async {
        await expectLater(
          db.execute('SELECT 1; SELECT 2'),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('errors: constraints without values, query, binding', () async {
        await db.execute(
          'INSERT INTO t (name) VALUES (?)',
          positional: ['secret-dup'],
        );
        Future<ConstraintViolationException> violation(
          String sql,
          List<Object?> p,
        ) => db
            .execute(sql, positional: p)
            .then<ConstraintViolationException>(
              (_) => fail('expected a violation'),
              onError: (Object e) => e as ConstraintViolationException,
            );
        final unique = await violation('INSERT INTO t (name) VALUES (?)', [
          'secret-dup',
        ]);
        expect(unique.kind, ConstraintKind.unique);
        expect(unique.code, '2067');
        expect(unique.message, isNot(contains('secret-dup')));
        final notNull = await violation('INSERT INTO t (name) VALUES (?)', [
          null,
        ]);
        expect(notNull.kind, ConstraintKind.notNull);
        final check = await violation(
          'INSERT INTO t (name, n) VALUES (?, -1)',
          ['other'],
        );
        expect(check.kind, ConstraintKind.check);
        await db.execute('CREATE TABLE child (p INTEGER REFERENCES t (id))');
        final fk = await violation('INSERT INTO child VALUES (?)', [999]);
        expect(fk.kind, ConstraintKind.foreignKey);

        await expectLater(
          db.execute('SELEC 1'),
          throwsA(isA<QueryException>()),
        );
        await expectLater(
          db.execute('SELECT * FROM missing_table'),
          throwsA(isA<QueryException>()),
        );
        await expectLater(
          db.execute('SELECT @a', named: {'b': 'secret-val'}),
          throwsA(
            isA<ArgumentError>().having(
              (e) => '$e',
              'message',
              isNot(contains('secret-val')),
            ),
          ),
        );
        await expectLater(
          db.execute('SELECT ?', positional: [Object()]),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          db.execute('SELECT ?', positional: [1], named: {'a': 1}),
          throwsA(isA<ArgumentError>()),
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

  test('capabilities', () async {
    final db = await SqliteConnection.inMemory();
    addTearDown(db.close);
    final c = db.capabilities;
    expect(c.dialect, 'sqlite');
    expect(c.positionalPlaceholder, PositionalPlaceholder.questionMark);
    expect(
      [c.transactionalDdl, c.returning, c.savepoints, c.lastInsertId],
      everyElement(isTrue),
    );
    expect(c.concurrentWriters, isFalse);
  });

  test('file data persists across close and reopen', () async {
    final path = newPath();
    final a = await SqliteConnection.open(path);
    await a.execute('CREATE TABLE p (x)');
    await a.execute('INSERT INTO p VALUES (?)', positional: [42]);
    await a.close();
    final b = await SqliteConnection.open(path);
    addTearDown(b.close);
    expect((await b.execute('SELECT x FROM p')).rows.single['x'], 42);
    final fk = await b.execute('PRAGMA foreign_keys');
    expect(fk.rows.single.valueAt(0), 1);
  });

  test('open failures are ConnectionException', () async {
    await expectLater(
      SqliteConnection.open('${dir.path}/no_such_dir/x.sqlite'),
      throwsA(isA<ConnectionException>()),
    );
    final junk = File(newPath())
      ..writeAsStringSync('this is not a sqlite database file at all' * 20);
    await expectLater(
      SqliteConnection.open(junk.path),
      throwsA(
        isA<ConnectionException>().having((e) => e.code, 'code', isNotNull),
      ),
    );
  });

  test('second connection on a locked file gets a retryable error', () async {
    final path = newPath();
    final a = await SqliteConnection.open(path);
    final b = await SqliteConnection.open(
      path,
      busyTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(a.close);
    addTearDown(b.close);
    await a.execute('CREATE TABLE l (x)');
    await a.transaction((tx) async {
      await expectLater(
        b.transaction((t) => t.execute('INSERT INTO l VALUES (1)')),
        throwsA(
          isA<TransactionException>().having(
            (e) => e.retryable,
            'retryable',
            isTrue,
          ),
        ),
      );
    });
    await b.transaction((t) => t.execute('INSERT INTO l VALUES (1)'));
  });
}
