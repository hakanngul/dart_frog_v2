import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_sqlite/src/error_mapper.dart';
import 'package:sqlite3/sqlite3.dart' as s;
import 'package:test/test.dart';

void main() {
  group('mapResultCode', () {
    ConstraintViolationException constraint(int code) =>
        mapResultCode(
              extendedCode: code,
              message: 'UNIQUE constraint failed: t.c (secret-value)',
            )
            as ConstraintViolationException;

    test('maps constraint codes to kinds', () {
      expect(constraint(2067).kind, ConstraintKind.unique);
      expect(constraint(1555).kind, ConstraintKind.unique);
      expect(constraint(2579).kind, ConstraintKind.unique);
      expect(constraint(1299).kind, ConstraintKind.notNull);
      expect(constraint(787).kind, ConstraintKind.foreignKey);
      expect(constraint(275).kind, ConstraintKind.check);
      expect(constraint(19).kind, ConstraintKind.unknown);
      expect(constraint(2067).code, '2067');
    });

    test('maps busy, connection and query codes', () {
      for (final code in [5, 6, 261, 517]) {
        final e = mapResultCode(extendedCode: code, message: 'm');
        expect(e, isA<TransactionException>());
        expect((e as TransactionException).retryable, isTrue);
      }
      for (final code in [14, 26, 11, 10, 3850]) {
        expect(
          mapResultCode(extendedCode: code, message: 'm'),
          isA<ConnectionException>(),
        );
      }
      final syntax = mapResultCode(extendedCode: 1, message: 'near "x"');
      expect(syntax, isA<QueryException>());
      expect(syntax.message, 'near "x"');
      final other = mapResultCode(extendedCode: 9, message: 'raw');
      expect(other.message, 'Query failed [9]');
      expect(other.code, '9');
    });

    test('messages never contain driver text for constraints', () {
      for (final code in [2067, 1299, 787, 275, 19, 5, 14]) {
        final e = mapResultCode(
          extendedCode: code,
          message: 'secret-value',
        );
        expect(e.message, isNot(contains('secret-value')));
        expect(e.message, contains('$code'));
      }
    });
  });

  group('mapSqliteError', () {
    test('maps SqliteException with the extended code and cause', () {
      final cause = s.SqliteException(
        extendedResultCode: 2067,
        message: 'UNIQUE constraint failed',
      );
      final e = mapSqliteError(cause);
      expect(e, isA<ConstraintViolationException>());
      expect(e.cause, same(cause));
    });

    test('maps other errors to a generic QueryException', () {
      final e = mapSqliteError(StateError('secret-value'));
      expect(e, isA<QueryException>());
      expect(e.message, 'Query failed');
    });
  });
}
