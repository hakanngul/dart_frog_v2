import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:postgres/postgres.dart' as pg;
import 'package:test/test.dart';

void main() {
  group('mapSqlState', () {
    test('constraint kinds', () {
      const kinds = {
        '23505': ConstraintKind.unique,
        '23503': ConstraintKind.foreignKey,
        '23502': ConstraintKind.notNull,
        '23514': ConstraintKind.check,
        '23001': ConstraintKind.unknown,
      };
      for (final MapEntry(key: code, value: kind) in kinds.entries) {
        final e = mapSqlState(code: code, message: 'm');
        expect(e, isA<ConstraintViolationException>());
        expect((e as ConstraintViolationException).kind, kind);
        expect(e.code, code);
      }
      final named = mapSqlState(
        code: '23505',
        message: 'm',
        constraintName: 'users_email_key',
      );
      expect(named.message, 'unique violation: users_email_key');
    });

    test('retryable, connection and query classes', () {
      for (final code in ['40001', '40P01']) {
        final e = mapSqlState(code: code, message: 'm');
        expect(e, isA<TransactionException>());
        expect((e as TransactionException).retryable, isTrue);
        expect(e.code, code);
      }
      for (final code in ['08006', '28P01', '57P01', '57P02', '57P03']) {
        expect(
          mapSqlState(code: code, message: 'm'),
          isA<ConnectionException>(),
        );
      }
      expect(mapSqlState(code: '08006', message: 'drv').message, 'drv');
      expect(mapSqlState(code: '42601', message: 'syntax').message, 'syntax');
      final other = mapSqlState(code: '22012', message: 'division by zero');
      expect(other, isA<QueryException>());
      expect(other.code, '22012');
      expect(other.message, isNot(contains('division')));
    });

    test('message never contains values or detail text', () {
      const secret = 'secret@example.com';
      final cause = StateError(secret);
      for (final code in [
        '23505',
        '23502',
        '40001',
        '57P01',
        '22001',
        'XX000',
      ]) {
        final e = mapSqlState(
          code: code,
          message: 'Key (email)=($secret) already exists',
          cause: cause,
        );
        expect(e.message, isNot(contains(secret)));
        expect(e.cause, same(cause));
      }
    });
  });

  test('mapPgError non-server errors', () {
    const socket = SocketException('refused');
    expect(mapPgError(socket), isA<ConnectionException>());
    expect(
      mapPgError(pg.PgException('not open'), sessionOpen: false),
      isA<ConnectionException>(),
    );
    expect(
      mapPgError(pg.PgException('x', severity: pg.Severity.fatal)),
      isA<ConnectionException>(),
    );
    expect(mapPgError(TimeoutException('pool')), isA<ConnectionException>());
    final infer = mapPgError(pg.PgException('Could not infer type of value'));
    expect(infer, isA<QueryException>());
    expect(infer.cause, isA<pg.PgException>());
    final other = mapPgError(StateError('x'));
    expect(other, isA<QueryException>());
    expect(other.cause, isA<StateError>());
  });
}
