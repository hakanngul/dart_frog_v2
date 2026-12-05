import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/frogkit_db_mysql.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('FROGKIT_TEST_MYSQL_URL is set when required', () {
    if (Platform.environment['FROGKIT_REQUIRE_MYSQL'] == 'true') {
      expect(
        testUrl,
        isNotNull,
        reason: 'must not be skipped when FROGKIT_REQUIRE_MYSQL=true',
      );
    }
  });

  group('integration', skip: skipReason, () {
    late MysqlConnection admin;
    late int adminId;
    final tables = <String>[];

    setUpAll(() async {
      admin = await MysqlConnection.open(testUrl!);
      final r = await admin.execute('SELECT CONNECTION_ID() AS id');
      adminId = r.rows.single.get<int>('id');
    });

    tearDownAll(() async {
      await admin.execute('SET FOREIGN_KEY_CHECKS = 0');
      for (final t in tables) {
        await admin.execute('DROP TABLE IF EXISTS $t');
      }
      await admin.close();
    });

    /// A fresh table name with a random suffix, dropped after all tests.
    String table(String prefix) {
      final name = '${prefix}_${randomId()}';
      tables.add(name);
      return name;
    }

    Future<int> tableCount(String name) async {
      final r = await admin.execute(
        'SELECT count(*) AS n FROM information_schema.tables '
        'WHERE table_schema = DATABASE() AND table_name = @t',
        named: {'t': name},
      );
      return r.rows.single.get<int>('n');
    }

    for (final MapEntry(key: kind, value: open) in openers.entries) {
      group(kind, () {
        late DatabaseConnection db;
        setUp(() async => db = await open());
        tearDown(() => db.close());

        test('capabilities, binding, types and UTC', () async {
          final caps = db.capabilities;
          expect(caps.dialect, anyOf('mysql', 'mariadb'));
          if (testDialect != null) expect(caps.dialect, testDialect);
          final placeholder = caps.positionalPlaceholder;
          expect(placeholder, PositionalPlaceholder.questionMark);
          expect(caps.transactionalDdl, isFalse);
          expect(caps.returning, isFalse);
          expect(caps.savepoints, isTrue);
          expect(caps.lastInsertId, isTrue);
          expect(caps.concurrentWriters, isTrue);

          final zone = await db.execute('SELECT @@session.time_zone AS tz');
          expect(zone.rows.single['tz'], '+00:00');

          final t = table('crud');
          await db.execute(
            'CREATE TABLE $t (id INT AUTO_INCREMENT PRIMARY KEY, '
            'name VARCHAR(50), ts DATETIME(6), tsp TIMESTAMP(6) NULL, '
            'd DATE, flag TINYINT(1), data BLOB, n DECIMAL(10,2), j JSON, '
            'x DOUBLE, f FLOAT, small TINYINT, txt TEXT)',
          );
          final when = DateTime.parse('2024-05-06T07:08:09.123456+03:00');
          final bytes = Uint8List.fromList([0, 1, 2, 255]);
          const text = 'Ğüşçö 日本 😀';
          final inserted = await db.execute(
            'INSERT INTO $t '
            '(name, ts, tsp, d, flag, data, n, j, x, f, small, txt) '
            'VALUES (@name, @ts, @ts, @d, @flag, @data, 1.50, '
            '\'{"a":1}\', @x, @f, 5, @txt)',
            named: {
              'name': 'one',
              'ts': when,
              'd': '2024-05-06',
              'flag': true,
              'data': bytes,
              'x': 2.5,
              'f': 1.1,
              'txt': text,
            },
          );
          expect(inserted.affectedRows, 1);
          expect(inserted.lastInsertId, 1);

          final second = await db.execute(
            'INSERT INTO $t (name, ts, flag) VALUES (?, ?, ?)',
            positional: [null, when.toLocal(), false],
          );
          expect(second.affectedRows, 1);
          expect(second.lastInsertId, 2);

          // The same rows through the text and the binary protocol.
          final textRows =
              (await db.execute('SELECT * FROM $t ORDER BY id')).rows;
          final binary = (await db.execute(
            'SELECT * FROM $t WHERE id > @z ORDER BY id',
            named: {'z': 0},
          ))
              .rows;
          expect(
            [for (final r in binary) r.toMap()],
            equals([for (final r in textRows) r.toMap()]),
          );
          final first = textRows.first;
          expect(first['name'], 'one');
          expect((first['ts']! as DateTime).isUtc, isTrue);
          expect(first['ts'], when.toUtc());
          expect(first['tsp'], when.toUtc());
          expect(first['d'], DateTime.utc(2024, 5, 6));
          expect(first['flag'], isTrue);
          expect(first['data'], bytes);
          expect(first['x'], 2.5);
          expect(first['f'], 1.1);
          expect(first['txt'], text);
          expect(first['small'], 5);
          expect(first['n'], isNotNull);
          expect(jsonDecode(first['j']! as String), {'a': 1});
          expect(textRows.last['name'], isNull);
          expect(textRows.last['flag'], isFalse);
          expect(textRows.last['ts'], when.toUtc());

          final updated = await db.execute(
            'UPDATE $t SET name = @n WHERE id > 0',
            named: {'n': 'z'},
          );
          expect(updated.affectedRows, 2);
          expect(updated.lastInsertId, isNull);
          // @@variables and @names in literals and comments are untouched.
          final literal = await db.execute(
            "SELECT '@n' AS a, @@session.time_zone AS b, @n AS c -- @n\n",
            named: {'n': 'v'},
          );
          expect(literal.rows.single.toMap(), {
            'a': '@n',
            'b': '+00:00',
            'c': 'v',
          });
          expect(
            () => db.execute('SELECT 1', positional: [1], named: {'a': 1}),
            throwsArgumentError,
          );
          expect(
            () => db.execute('SELECT @missing', named: {'a': 1}),
            throwsArgumentError,
          );
        });

        test('transactions, savepoints and implicit DDL commit', () async {
          final t = table('tx');
          await db.execute('CREATE TABLE $t (id INT PRIMARY KEY)');
          Future<int> count() async => (await db.execute(
                'SELECT count(*) AS n FROM $t',
              ))
                  .rows
                  .single
                  .get<int>('n');

          await db.transaction((tx) async {
            await tx.execute('INSERT INTO $t VALUES (@id)', named: {'id': 1});
          });
          expect(await count(), 1);

          await expectLater(
            db.transaction((tx) async {
              await tx.execute('INSERT INTO $t VALUES (2)');
              throw StateError('boom');
            }),
            throwsStateError,
          );
          expect(await count(), 1);

          late Transaction leaked;
          await db.transaction((tx) async {
            leaked = tx;
            await tx.execute('INSERT INTO $t VALUES (3)');
            await expectLater(
              tx.savepoint((sp) async {
                await sp.savepoint((inner) async {
                  await inner.execute('INSERT INTO $t VALUES (4)');
                });
                await expectLater(
                  tx.execute('SELECT 1'),
                  throwsA(isA<TransactionException>()),
                );
                await sp.execute('INSERT INTO $t VALUES (5)');
                throw StateError('inner');
              }),
              throwsStateError,
            );
            await tx.savepoint(
              (sp) => sp.execute('INSERT INTO $t VALUES (6)'),
            );
          });
          final ids = (await db.execute('SELECT id FROM $t ORDER BY id'))
              .rows
              .map((r) => r.get<int>('id'))
              .toList();
          expect(ids, [1, 3, 6]);
          await expectLater(
            leaked.execute('SELECT 1'),
            throwsA(isA<TransactionException>()),
          );

          // close() inside the action would wait for itself.
          await db.transaction((tx) async {
            await expectLater(
              () => db.close(),
              throwsA(isA<TransactionException>()),
            );
          });

          // DDL commits implicitly: the insert before it survives the
          // rollback and the table exists.
          final ddl = table('ddl');
          await expectLater(
            db.transaction((tx) async {
              await tx.execute('INSERT INTO $t VALUES (8)');
              await tx.execute('CREATE TABLE $ddl (id INT)');
              throw StateError('undo');
            }),
            throwsStateError,
          );
          expect(await tableCount(ddl), 1);
          expect(await count(), 4);
        });

        test('error mapping without bound values', () async {
          final parent = table('parent');
          final child = table('child');
          await db.execute('CREATE TABLE $parent (id INT PRIMARY KEY)');
          await db.execute(
            'CREATE TABLE $child (id INT PRIMARY KEY, '
            'u VARCHAR(50) UNIQUE, '
            'p INT, FOREIGN KEY (p) REFERENCES $parent (id), '
            "req VARCHAR(10) NOT NULL DEFAULT 'x', "
            'q INT, CONSTRAINT ${child}_q CHECK (q > 0))',
          );
          await db.execute('INSERT INTO $parent VALUES (1)');
          await db.execute("INSERT INTO $child (id, u) VALUES (1, 'taken')");

          Future<DatabaseException> failure(
            String sql,
            Map<String, Object?> named,
          ) async {
            try {
              await db.execute(sql, named: named);
            } on DatabaseException catch (e) {
              return e;
            }
            throw StateError('expected a failure');
          }

          const secret = 'secret-value-9876';
          final unique = await failure(
            'INSERT INTO $child (id, u) VALUES (@id, @s)',
            {'id': 2, 's': 'taken'},
          );
          final notNull = await failure(
            'INSERT INTO $child (id, req) VALUES (@id, NULL)',
            {'id': 3},
          );
          final fk = await failure(
            'INSERT INTO $child (id, p) VALUES (4, @p)',
            {'p': 987654},
          );
          final check = await failure(
            'INSERT INTO $child (id, q) VALUES (5, @q)',
            {'q': -4242},
          );
          await db.execute('INSERT INTO $child (id, p) VALUES (6, 1)');
          final fkParent = await failure(
            'DELETE FROM $parent WHERE id = @id',
            {'id': 1},
          );
          final syntax = await failure('SELEC @a', {'a': secret});
          final missing = await failure('SELECT * FROM nope_${randomId()}', {});
          final kinds = {
            '1062': ConstraintKind.unique,
            '1048': ConstraintKind.notNull,
            '1452': ConstraintKind.foreignKey,
            '1451': ConstraintKind.foreignKey,
            '3819': ConstraintKind.check,
            '4025': ConstraintKind.check,
          };
          for (final e in [unique, notNull, fk, fkParent, check]) {
            expect(e, isA<ConstraintViolationException>());
            expect((e as ConstraintViolationException).kind, kinds[e.code]);
            expect(e.cause, isNotNull);
            expect(e.message, isNot(contains(secret)));
            expect(e.message, isNot(contains('taken')));
            expect(e.message, isNot(contains('987654')));
            expect(e.message, isNot(contains('-4242')));
          }
          expect(unique.code, '1062');
          expect(syntax, isA<QueryException>());
          expect(syntax.code, '1064');
          expect(missing, isA<QueryException>());
          expect(missing.code, '1146');
          expect(fkParent.code, '1451');
        });
      });
    }

    test('TLS follows sslMode', () async {
      Future<String> cipher(String url) async {
        final c = await MysqlConnection.open(url);
        try {
          final r = await c.execute("SHOW STATUS LIKE 'Ssl_cipher'");
          return r.rows.single.get<String>('Value');
        } finally {
          await c.close();
        }
      }

      expect(await cipher(urlWith(sslMode: 'require')), isNotEmpty);
      expect(await cipher(urlWith(sslMode: 'disable')), isEmpty);
    });

    test('bad port, password, database and URL', () async {
      final openers = <Future<DatabaseConnection> Function(String)>[
        MysqlConnection.open,
        MysqlPool.open,
      ];
      for (final open in openers) {
        await expectLater(
          open(urlWith(port: 1)),
          throwsA(isA<ConnectionException>()),
        );
        await expectLater(
          open(urlWith(password: 'definitely-wrong')),
          throwsA(
            isA<ConnectionException>().having((e) => e.code, 'code', '1045'),
          ),
        );
        await expectLater(
          open(
            Uri.parse(testUrl!).replace(path: '/no_such_db_x').toString(),
          ),
          throwsA(
            isA<ConnectionException>()
                .having((e) => e.code, 'code', anyOf('1044', '1049')),
          ),
        );
        await expectLater(open('postgres://x/y'), throwsArgumentError);
      }
    });

    // `swallow`: the action catches the deadlock and goes on. `inSavepoint`:
    // the deadlocking statement runs inside a savepoint.
    Future<Object?> deadlockRun(
      DatabaseConnection db,
      String t,
      int first,
      int second,
      Completer<void> mine,
      Completer<void> other,
      List<bool> guarded, {
      required bool swallow,
      required bool inSavepoint,
    }) =>
        db.transaction((tx) async {
          await tx.execute(
            'UPDATE $t SET v = v + 1 WHERE id = @id',
            named: {'id': first},
          );
          mine.complete();
          await other.future;
          final sql = 'UPDATE $t SET v = v + 1 WHERE id = @id';
          final update = inSavepoint
              ? tx.savepoint(
                  (sp) => sp.execute(
                    sql,
                    named: {'id': second},
                  ),
                )
              : tx.execute(sql, named: {'id': second});
          if (!swallow) {
            await update;
            return;
          }
          try {
            await update;
          } on TransactionException {
            // The server rolled everything back: nothing may autocommit.
            try {
              await tx.execute(
                'INSERT INTO $t VALUES (@id, 0)',
                named: {'id': 100 + first},
              );
            } on TransactionException catch (e) {
              guarded.add(e.retryable);
            }
          }
        }).then<Object?>((_) => null, onError: (Object e) => e);

    for (final (swallow, inSavepoint) in [
      (false, false),
      (true, false),
      (true, true),
    ]) {
      test(
          'deadlock is retryable (swallowed: $swallow, '
          'savepoint: $inSavepoint)', () async {
        final t = table('dead');
        await admin.execute(
          'CREATE TABLE $t (id INT PRIMARY KEY, v INT) ENGINE=InnoDB',
        );
        await admin.execute('INSERT INTO $t VALUES (1, 0), (2, 0)');
        final a = await MysqlConnection.open(testUrl!);
        final b = await MysqlConnection.open(testUrl!);
        addTearDown(a.close);
        addTearDown(b.close);
        final aReady = Completer<void>();
        final bReady = Completer<void>();
        final guarded = <bool>[];
        Future<Object?> run(
          DatabaseConnection db,
          int first,
          int second,
          Completer<void> mine,
          Completer<void> other,
        ) =>
            deadlockRun(
              db,
              t,
              first,
              second,
              mine,
              other,
              guarded,
              swallow: swallow,
              inSavepoint: inSavepoint,
            );
        final results = await Future.wait([
          run(a, 1, 2, aReady, bReady),
          run(b, 2, 1, bReady, aReady),
        ]);
        final failed = results.whereType<Object>().toList();
        expect(failed, hasLength(1));
        expect(
          failed.single,
          isA<TransactionException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.code, 'code', '1213')
              .having(
                (e) => e.message.contains('rolled back'),
                'COMMIT guard',
                swallow,
              ),
        );
        // Statements after the caught deadlock failed (retryable) and the
        // insert did not persist.
        expect(guarded, swallow ? [true] : isEmpty);
        final stray = await admin.execute(
          'SELECT count(*) AS n FROM $t WHERE id >= 100',
        );
        expect(stray.rows.single['n'], 0);
        // Neither session is broken (a broken one throws ConnectionException).
        await a.execute('SELECT 1');
        await b.execute('SELECT 1');
      });
    }

    group('lifecycle', () {
      for (final MapEntry(key: kind, value: open) in openers.entries) {
        test('$kind: no leftover threads after many transactions', () async {
          final db = await open();
          final t = table('leak');
          await db.execute('CREATE TABLE $t (id INT PRIMARY KEY)');
          var next = 0;
          Future<void> work(int i) async {
            try {
              await db.transaction((tx) async {
                await tx.execute(
                  'INSERT INTO $t VALUES (@id)',
                  named: {'id': next++},
                );
                if (i % 3 == 1) throw StateError('rollback');
                if (i % 3 == 2) await tx.execute('SELECT * FROM missing_$t');
              });
            } on Object {
              // expected for rollback and failing transactions
            }
          }

          await Future.wait([for (var i = 0; i < 30; i++) work(i)]);
          expect(await threadCount(admin, adminId), greaterThan(0));
          await db.close();
          await db.close();
          expect(db.isClosed, isTrue);
          expect(await threadsAfterClose(admin, adminId), 0);
          await expectLater(
            db.execute('SELECT 1'),
            throwsA(isA<ConnectionException>()),
          );
          await expectLater(
            db.transaction((tx) async {}),
            throwsA(isA<ConnectionException>()),
          );
        });

        test('$kind: close lets a running statement finish', () async {
          final db = await open();
          final running = db.execute('SELECT SLEEP(1), 7 AS v');
          final closing = db.close();
          await expectLater(
            db.execute('SELECT 1'),
            throwsA(isA<ConnectionException>()),
          );
          expect((await running).rows.single['v'], 7);
          await closing;
          expect(db.isClosed, isTrue);
        });
      }

      Future<void> kill(int id) async {
        await admin.execute('KILL $id');
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }

      test('a killed session surfaces ConnectionException', () async {
        final db = await MysqlConnection.open(testUrl!);
        final id = (await db.execute('SELECT CONNECTION_ID() AS id'))
            .rows
            .single
            .get<int>('id');
        await kill(id);
        await expectLater(
          db.execute('SELECT 1'),
          throwsA(isA<ConnectionException>()),
        );
        await db.close();
      });

      test('pool discards a killed session and keeps serving', () async {
        final pool = await MysqlPool.open(testUrl!, maxConnections: 1);
        addTearDown(pool.close);
        await expectLater(
          pool.transaction((tx) async {
            final id = (await tx.execute('SELECT CONNECTION_ID() AS id'))
                .rows
                .single
                .get<int>('id');
            await kill(id);
            await tx.execute('SELECT 1');
          }),
          throwsA(isA<ConnectionException>()),
        );
        expect((await pool.execute('SELECT 7 AS v')).rows.single['v'], 7);
        await pool.transaction((tx) => tx.execute('SELECT 1'));
      });

      test('pool runs concurrently and recovers after failing transactions',
          () async {
        final pool = await MysqlPool.open(testUrl!, maxConnections: 2);
        addTearDown(pool.close);
        for (var i = 0; i < 6; i++) {
          await expectLater(
            pool.transaction((tx) => tx.execute('SELECT * FROM nope_$i')),
            throwsA(isA<QueryException>()),
          );
        }
        final watch = Stopwatch()..start();
        await Future.wait([
          pool.transaction((tx) => tx.execute('SELECT SLEEP(1)')),
          pool.execute('SELECT SLEEP(1)'),
        ]);
        expect(watch.elapsed, lessThan(const Duration(milliseconds: 1900)));

        // The callback's own errors pass through unchanged.
        await expectLater(
          pool.transaction<void>((tx) => throw TimeoutException('mine')),
          throwsA(isA<TimeoutException>()),
        );
        // close() from inside a transaction would wait for itself.
        await pool.transaction((tx) async {
          await expectLater(
            pool.close,
            throwsA(isA<TransactionException>()),
          );
          // Another pooled session is available when maxConnections > 1.
          await pool.execute('SELECT 1');
        });
      });

      test('maxConnections 1: using the pool inside its transaction fails',
          () async {
        final pool = await MysqlPool.open(testUrl!, maxConnections: 1);
        addTearDown(pool.close);
        await expectLater(
          pool.transaction((tx) => pool.execute('SELECT 1')),
          throwsA(isA<TransactionException>()),
        );
        await expectLater(
          pool.transaction((tx) => pool.transaction((_) async {})),
          throwsA(isA<TransactionException>()),
        );
        await pool.transaction((tx) => tx.execute('SELECT 1'));
      });

      test('pool close is idempotent and later work fails', () async {
        final pool = await MysqlPool.open(testUrl!, maxConnections: 2);
        await pool.close();
        await pool.close();
        expect(pool.isClosed, isTrue);
        await expectLater(
          pool.execute('SELECT 1'),
          throwsA(isA<ConnectionException>()),
        );
      });

      test('pool acquisition failure is a ConnectionException', () async {
        final proxy = await TestProxy.start();
        final pool = await MysqlPool.open(
          urlWith(host: '127.0.0.1', port: proxy.port),
          maxConnections: 2,
        );
        addTearDown(pool.close);
        expect((await pool.execute('SELECT 7 AS v')).rows.single['v'], 7);
        await proxy.stop();
        // Poll until the pool has noticed the dead idle connection and the
        // next call fails while acquiring a new one.
        Object? last;
        for (var i = 0; i < 40; i++) {
          try {
            await pool.execute('SELECT 1');
          } on ConnectionException catch (e) {
            last = e;
            if (e.message.contains('acquire')) break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(
          last,
          isA<ConnectionException>()
              .having((e) => e.message, 'message', contains('acquire')),
        );
        await expectLater(
          pool.transaction((tx) async {}),
          throwsA(isA<ConnectionException>()),
        );
      });
    });
  });
}
