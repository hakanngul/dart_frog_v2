import 'dart:async';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

class _FakeConnection extends TransactionalConnection {
  _FakeConnection({this.savepointsSupported = true});

  final bool savepointsSupported;
  final log = <String>[];
  final failing = <String>{};

  @override
  DatabaseCapabilities get capabilities => DatabaseCapabilities(
        dialect: 'fake',
        positionalPlaceholder: PositionalPlaceholder.questionMark,
        savepoints: savepointsSupported,
      );

  @override
  Future<QueryResult> executeOnSession(
    String sql,
    List<Object?> positional,
    Map<String, Object?> named,
  ) async {
    log.add(sql);
    await Future<void>.delayed(Duration.zero);
    if (failing.contains(sql)) throw StateError('driver: $sql');
    return QueryResult(columns: [], rows: []);
  }

  @override
  Future<void> closeSession() async => log.add('closed');
}

void main() {
  group('TransactionalConnection', () {
    test('commits, rolls back, nests savepoints and guards usage', () async {
      final db = _FakeConnection();
      late Transaction leaked;
      expect(await db.transaction((tx) async => leaked = tx), same(leaked));
      expect(db.log, ['BEGIN', 'COMMIT']);
      await expectLater(
        leaked.execute('X'),
        throwsA(isA<TransactionException>()),
      );
      await expectLater(
        leaked.savepoint((_) async {}),
        throwsA(isA<TransactionException>()),
      );

      db.log.clear();
      await expectLater(
        db.transaction((tx) async {
          await tx.savepoint((sp) async {});
          await tx.savepoint<void>((sp) async => throw StateError('x'));
        }),
        throwsStateError,
      );
      expect(db.log, [
        'BEGIN',
        'SAVEPOINT sp_0',
        'RELEASE SAVEPOINT sp_0',
        'SAVEPOINT sp_1',
        'ROLLBACK TO SAVEPOINT sp_1',
        'RELEASE SAVEPOINT sp_1',
        'ROLLBACK',
      ]);

      await expectLater(
        db.execute('X', positional: [1], named: {'a': 1}),
        throwsArgumentError,
      );
      await expectLater(
        _FakeConnection(savepointsSupported: false).transaction(
          (tx) => tx.savepoint((_) async {}),
        ),
        throwsA(isA<UnsupportedFeatureException>()),
      );

      await db.close();
      await db.close();
      expect(db.isClosed, isTrue);
      expect(db.log.where((e) => e == 'closed'), hasLength(1));
      await expectLater(db.execute('X'), throwsA(isA<ConnectionException>()));
    });

    test('concurrent transactions serialize', () async {
      final db = _FakeConnection();
      Future<void> run(int i) => db.transaction((tx) async {
            await tx.execute('Q$i');
          });
      await Future.wait([run(1), run(2)]);
      expect(db.log, ['BEGIN', 'Q1', 'COMMIT', 'BEGIN', 'Q2', 'COMMIT']);
    });

    test('re-entrant calls throw; rollback failure keeps original error',
        () async {
      final db = _FakeConnection();
      for (final call in <Future<Object?> Function()>[
        () => db.execute('X'),
        () => db.transaction<void>((_) async {}),
        db.close,
      ]) {
        await expectLater(
          db.transaction<Object?>((_) => call()),
          throwsA(
            isA<TransactionException>()
                .having((e) => e.retryable, 'retryable', isFalse),
          ),
        );
      }

      db.failing.addAll(['ROLLBACK', 'ROLLBACK TO SAVEPOINT sp_0']);
      await expectLater(
        db.transaction(
          (tx) => tx.savepoint<void>((_) async => throw ArgumentError('orig')),
        ),
        throwsArgumentError,
      );
    });
  });
}
