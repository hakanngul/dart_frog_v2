import 'dart:async';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

class _FakeConnection extends TransactionalConnection {
  _FakeConnection({this.savepointsSupported = true});

  final bool savepointsSupported;
  final log = <String>[];
  final failing = <String>{};
  final errors = <String, Object>{};
  bool failClose = false;
  var _busy = false;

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
    if (_busy) throw StateError('overlapping statements: $sql');
    _busy = true;
    log.add(sql);
    await Future<void>.delayed(Duration.zero);
    _busy = false;
    final error = errors[sql];
    if (error != null) Error.throwWithStackTrace(error, StackTrace.current);
    if (failing.contains(sql)) throw StateError('driver: $sql');
    return QueryResult(columns: [], rows: []);
  }

  @override
  Future<void> closeSession() async {
    if (failClose) {
      failClose = false;
      throw StateError('close failed');
    }
    log.add('closed');
  }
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

    test('hardening: held set, tx queue, broken session, errors, close',
        () async {
      final a = _FakeConnection();
      final b = _FakeConnection();
      await expectLater(
        a.transaction((_) => b.transaction((_) => a.execute('X'))),
        throwsA(isA<TransactionException>()),
      );

      final gate = Completer<void>();
      late Future<Object?> late0;
      await a.transaction((tx) async {
        late0 = gate.future.then((_) => a.execute('late'));
        await Future.wait([tx.execute('q1'), tx.execute('q2')]);
        await Future.wait([
          tx.savepoint((sp) => sp.execute('s1')),
          tx.execute('q3'),
        ]);
      });
      gate.complete();
      await late0;
      expect(a.log.last, 'late');

      final c = _FakeConnection();
      c.errors['BEGIN'] = QueryException('nope', code: '42', cause: 'raw');
      await expectLater(
        c.transaction((_) async {}),
        throwsA(
          isA<TransactionException>()
              .having((e) => e.code, 'code', '42')
              .having((e) => e.cause, 'cause', 'raw'),
        ),
      );
      c.errors['BEGIN'] = TransactionException('t', retryable: true);
      await expectLater(
        c.transaction((_) async {}),
        throwsA(
          isA<TransactionException>().having((e) => e.retryable, 'r', isTrue),
        ),
      );
      c.errors['BEGIN'] = StateError('plain');
      await expectLater(
        c.transaction((_) async {}),
        throwsA(isA<TransactionException>()),
      );
      c.errors.clear();
      c.failing.add('ROLLBACK');
      await expectLater(
        c.transaction<void>((_) async => throw ArgumentError('orig')),
        throwsArgumentError,
      );
      await expectLater(c.execute('X'), throwsA(isA<ConnectionException>()));

      final d = _FakeConnection()..failClose = true;
      await expectLater(d.close(), throwsStateError);
      expect(d.isClosed, isFalse);
      await d.close();
      expect(d.isClosed, isTrue);
    });

    test('savepoint re-entry throws; commit drains queue and keeps kind',
        () async {
      final db = _FakeConnection();
      await expectLater(
        db.transaction((tx) => tx.savepoint((_) => tx.execute('x'))),
        throwsA(isA<TransactionException>()),
      );
      await expectLater(
        db.transaction(
          (tx) => tx.savepoint((sp) => sp.savepoint((_) => sp.execute('y'))),
        ),
        throwsA(isA<TransactionException>()),
      );

      db.log.clear();
      await db.transaction((tx) async {
        unawaited(tx.execute('u'));
      });
      expect(db.log, ['BEGIN', 'u', 'COMMIT']);

      db.errors['COMMIT'] = ConstraintViolationException(
        'deferred',
        kind: ConstraintKind.foreignKey,
      );
      await expectLater(
        db.transaction((_) async {}),
        throwsA(
          isA<ConstraintViolationException>()
              .having((e) => e.kind, 'kind', ConstraintKind.foreignKey),
        ),
      );
    });
  });
}
