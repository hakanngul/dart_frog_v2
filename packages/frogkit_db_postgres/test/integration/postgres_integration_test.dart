import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/frogkit_db_postgres.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('FROGKIT_TEST_POSTGRES_URL is set when required', () {
    if (Platform.environment['FROGKIT_REQUIRE_POSTGRES'] == 'true') {
      expect(
        testUrl,
        isNotNull,
        reason: 'must not be skipped when FROGKIT_REQUIRE_POSTGRES=true',
      );
    }
  });

  group('integration', skip: skipReason, () {
    final id = randomId();
    late PostgresConnection admin;
    final tables = <String>[];

    setUpAll(() async {
      admin = await PostgresConnection.open(
        testUrl!,
        applicationName: 'frogkit_it_admin_$id',
      );
    });

    tearDownAll(() async {
      for (final t in tables) {
        await admin.execute('DROP TABLE IF EXISTS $t CASCADE');
      }
      await admin.close();
    });

    /// A fresh table name with a random suffix, dropped after all tests.
    String table(String prefix) {
      final name = '${prefix}_${randomId()}';
      tables.add(name);
      return name;
    }

    for (final MapEntry(key: kind, value: open) in openers.entries) {
      group(kind, () {
        late DatabaseConnection db;
        setUp(() async => db = await open('frogkit_it_${kind}_${randomId()}'));
        tearDown(() => db.close());

        test('capabilities, binding, types and RETURNING', () async {
          final caps = db.capabilities;
          expect(caps.dialect, 'postgres');
          expect(
            caps.positionalPlaceholder,
            PositionalPlaceholder.dollarNumbered,
          );
          expect(
            caps.transactionalDdl && caps.returning && caps.savepoints,
            isTrue,
          );
          expect(caps.concurrentWriters, isTrue);
          expect(caps.lastInsertId, isFalse);

          final t = table('crud');
          await db.execute(
            'CREATE TABLE $t (id serial PRIMARY KEY, name text, '
            'ts timestamptz, flag boolean, data bytea, n numeric, j jsonb, '
            'x double precision)',
          );
          final when = DateTime.parse('2024-05-06T07:08:09+03:00');
          final bytes = Uint8List.fromList([0, 1, 2, 255]);
          final inserted = await db.execute(
            'INSERT INTO $t (name, ts, flag, data, n, j, x) '
            'VALUES (@name, @ts, @flag, @data, 1.50, \'{"a":1}\', @x) '
            'RETURNING id',
            named: {
              'name': 'one',
              'ts': when,
              'flag': true,
              'data': bytes,
              'x': 2.5,
            },
          );
          expect(inserted.rows.single.get<int>('id'), 1);
          expect(inserted.affectedRows, 1);
          expect(inserted.lastInsertId, isNull);

          final second = await db.execute(
            'INSERT INTO $t (name, ts, flag) VALUES (\$1, \$2, \$3)',
            positional: [null, when.toLocal(), false],
          );
          expect(second.affectedRows, 1);

          final rows = (await db.execute('SELECT * FROM $t ORDER BY id')).rows;
          final first = rows.first;
          expect(first['name'], 'one');
          expect((first['ts']! as DateTime).isUtc, isTrue);
          expect(first['ts'], when.toUtc());
          expect(first['flag'], isTrue);
          expect(first['data'], bytes);
          expect(first['x'], 2.5);
          // numeric and jsonb pass through whatever the driver returns.
          expect(first['n'], isNotNull);
          expect(first['j'], {'a': 1});
          expect(rows.last['name'], isNull);
          expect(rows.last['flag'], isFalse);

          final updated = await db.execute(
            'UPDATE $t SET name = @n WHERE id > 0',
            named: {'n': 'z'},
          );
          expect(updated.affectedRows, 2);
          expect(
            () => db.execute('SELECT 1', positional: [1], named: {'a': 1}),
            throwsArgumentError,
          );
        });

        test('transactions, savepoints and DDL', () async {
          final t = table('tx');
          await db.execute('CREATE TABLE $t (id int PRIMARY KEY)');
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

          // Savepoint: inner failure rolls back only the inner part; the
          // enclosing tx is unusable inside the savepoint action.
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

          // An action that swallows a database error must not look committed.
          await expectLater(
            db.transaction((tx) async {
              await tx.execute('INSERT INTO $t VALUES (7)');
              await tx.execute('INSERT INTO $t VALUES (7)').then<void>(
                    (_) {},
                    onError: (Object _) {},
                  );
            }),
            throwsA(
              isA<TransactionException>()
                  .having((e) => e.retryable, 'retryable', isFalse),
            ),
          );
          expect(await count(), 3);

          // Transactional DDL.
          final ddl = table('ddl');
          await expectLater(
            db.transaction((tx) async {
              await tx.execute('CREATE TABLE $ddl (id int)');
              throw StateError('undo');
            }),
            throwsStateError,
          );
          final exists = await db.execute(
            'SELECT to_regclass(@t) AS r',
            named: {'t': ddl},
          );
          expect(exists.rows.single['r'], isNull);
        });

        test('error mapping without bound values', () async {
          final parent = table('parent');
          final child = table('child');
          await db.execute('CREATE TABLE $parent (id int PRIMARY KEY)');
          await db.execute(
            'CREATE TABLE $child (id int PRIMARY KEY, '
            'p int REFERENCES $parent (id), '
            "req text NOT NULL DEFAULT 'x', "
            'q int CHECK (q > 0), '
            'dp int REFERENCES $parent (id) DEFERRABLE INITIALLY DEFERRED)',
          );
          await db.execute('INSERT INTO $parent VALUES (1)');
          await db.execute('INSERT INTO $child (id) VALUES (1)');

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
            'INSERT INTO $child (id, req) VALUES (@id, @s)',
            {'id': 1, 's': secret},
          );
          final notNull = await failure(
            'INSERT INTO $child (id, req) VALUES (@id, NULL)',
            {'id': 2},
          );
          final fk = await failure(
            'INSERT INTO $child (id, p) VALUES (3, @p)',
            {'p': 987654},
          );
          final check = await failure(
            'INSERT INTO $child (id, q) VALUES (4, @q)',
            {'q': -4242},
          );
          final syntax = await failure('SELEC @a', {'a': secret});
          final kinds = {
            '23505': ConstraintKind.unique,
            '23502': ConstraintKind.notNull,
            '23503': ConstraintKind.foreignKey,
            '23514': ConstraintKind.check,
          };
          for (final e in [unique, notNull, fk, check]) {
            expect(e, isA<ConstraintViolationException>());
            expect((e as ConstraintViolationException).kind, kinds[e.code]);
            expect(e.cause, isNotNull);
          }
          expect(syntax, isA<QueryException>());
          expect(syntax.code, '42601');
          for (final e in [unique, notNull, fk, check, syntax]) {
            expect(e.message, isNot(contains(secret)));
            expect(e.message, isNot(contains('987654')));
            expect(e.message, isNot(contains('-4242')));
          }

          // Retryable conflict.
          await expectLater(
            db.transaction(
              (tx) => tx.execute(
                r"DO $$ BEGIN RAISE EXCEPTION USING ERRCODE='40001'; END $$",
              ),
            ),
            throwsA(
              isA<TransactionException>()
                  .having((e) => e.retryable, 'retryable', isTrue)
                  .having((e) => e.code, 'code', '40001'),
            ),
          );

          // A deferred constraint fails at COMMIT.
          await expectLater(
            db.transaction(
              (tx) =>
                  tx.execute('INSERT INTO $child (id, dp) VALUES (5, 424242)'),
            ),
            throwsA(
              isA<ConstraintViolationException>()
                  .having((e) => e.kind, 'kind', ConstraintKind.foreignKey),
            ),
          );
          expect(
            (await db.execute('SELECT count(*) AS n FROM $child WHERE id = 5'))
                .rows
                .single['n'],
            0,
          );
        });
      });
    }

    test('bad port, password and URL', () async {
      final openers = <Future<DatabaseConnection> Function(String)>[
        PostgresConnection.open,
        PostgresPool.open,
      ];
      for (final open in openers) {
        await expectLater(
          open(urlWith(port: 1)),
          throwsA(isA<ConnectionException>()),
        );
        await expectLater(
          open(urlWith(password: 'definitely-wrong')),
          throwsA(
            isA<ConnectionException>().having((e) => e.code, 'code', '28P01'),
          ),
        );
        await expectLater(open('mysql://x/y'), throwsArgumentError);
        // The test server has no TLS, so the default sslMode=require fails.
        await expectLater(
          open(testUrl!.replaceAll('sslMode=disable', 'sslMode=require')),
          throwsA(isA<ConnectionException>()),
        );
      }
    });

    group('lifecycle', () {
      for (final MapEntry(key: kind, value: open) in openers.entries) {
        test('$kind: no leftover sessions after many transactions', () async {
          final app = 'frogkit_it_leak_${kind}_${randomId()}';
          final db = await open(app);
          final t = table('leak');
          await db.execute('CREATE TABLE $t (id int PRIMARY KEY)');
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
          expect(await sessionCount(admin, app), greaterThan(0));
          await db.close();
          await db.close();
          expect(db.isClosed, isTrue);
          expect(await sessionsAfterClose(admin, app), 0);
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
          final db = await open('frogkit_it_close_${kind}_${randomId()}');
          final running = db.execute('SELECT pg_sleep(0.5), 7 AS v');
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

      test('a killed backend surfaces ConnectionException', () async {
        final db = await PostgresConnection.open(
          testUrl!,
          applicationName: 'frogkit_it_kill_${randomId()}',
        );
        final pid = (await db.execute('SELECT pg_backend_pid() AS p'))
            .rows
            .single
            .get<int>('p');
        await admin.execute(
          'SELECT pg_terminate_backend(@pid, 5000)',
          named: {'pid': pid},
        );
        await expectLater(
          db.execute('SELECT 1'),
          throwsA(isA<ConnectionException>()),
        );
        await db.close();
      });

      test('pool runs concurrently and recovers after failing transactions',
          () async {
        final pool = await PostgresPool.open(
          testUrl!,
          maxConnections: 2,
          applicationName: 'frogkit_it_pool_${randomId()}',
        );
        addTearDown(pool.close);
        for (var i = 0; i < 6; i++) {
          await expectLater(
            pool.transaction((tx) => tx.execute('SELECT * FROM nope_$i')),
            throwsA(isA<QueryException>()),
          );
        }
        final watch = Stopwatch()..start();
        await Future.wait([
          pool.transaction((tx) => tx.execute('SELECT pg_sleep(2)')),
          pool.execute('SELECT pg_sleep(2)'),
        ]);
        expect(watch.elapsed, lessThan(const Duration(milliseconds: 3990)));

        // Failing to acquire a session (server-side connection limit) is a
        // ConnectionException; the callback's own errors pass through.
        final role = 'frogkit_it_role_${randomId()}';
        await admin.execute(
          "CREATE ROLE $role LOGIN PASSWORD 'pw' CONNECTION LIMIT 1",
        );
        addTearDown(() => admin.execute('DROP ROLE IF EXISTS $role'));
        final limited = await PostgresPool.open(
          Uri.parse(testUrl!).replace(userInfo: '$role:pw').toString(),
          maxConnections: 2,
          applicationName: 'frogkit_it_limit_${randomId()}',
        );
        addTearDown(limited.close);
        final busy =
            limited.transaction((tx) => tx.execute('SELECT pg_sleep(1)'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await expectLater(
          limited.execute('SELECT 1'),
          throwsA(isA<ConnectionException>()),
        );
        await expectLater(
          limited.transaction((tx) async {}),
          throwsA(isA<ConnectionException>()),
        );
        await busy;
        await expectLater(
          limited.transaction<void>((tx) => throw TimeoutException('mine')),
          throwsA(isA<TimeoutException>()),
        );
      });
    });
  });
}
