import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

void main() {
  group('DatabaseException', () {
    test('every subclass is a DatabaseException', () {
      final all = <DatabaseException>[
        DatabaseException('m'),
        ConnectionException('m'),
        QueryException('m'),
        ConstraintViolationException('m', kind: ConstraintKind.unique),
        TransactionException('m'),
        UnsupportedFeatureException('m'),
      ];
      expect(all, everyElement(isA<DatabaseException>()));
    });

    test('kind and retryable are kept', () {
      final c = ConstraintViolationException('m', kind: ConstraintKind.notNull);
      final t = TransactionException('m', retryable: true);
      expect(c.kind, ConstraintKind.notNull);
      expect(t.retryable, isTrue);
      expect(TransactionException('m').retryable, isFalse);
    });

    test('toString contains message and code, code is optional', () {
      final cause = StateError('x');
      final e = QueryException('boom', code: '42601', cause: cause);
      expect(e.toString(), contains('boom'));
      expect(e.toString(), contains('42601'));
      expect(e.cause, same(cause));
      expect(QueryException('plain').toString(), isNot(contains('[')));
    });
  });
}
