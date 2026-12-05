import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/src/error_mapper.dart';
import 'package:mysql_dart/exception.dart';
import 'package:test/test.dart';

void main() {
  const secret = 'secret-value';

  test('constraint errnos map to kinds without the driver message', () {
    const table = {
      1062: ConstraintKind.unique,
      1586: ConstraintKind.unique,
      1048: ConstraintKind.notNull,
      1364: ConstraintKind.notNull,
      1451: ConstraintKind.foreignKey,
      1452: ConstraintKind.foreignKey,
      3819: ConstraintKind.check,
      4025: ConstraintKind.check,
    };
    for (final MapEntry(key: errno, value: kind) in table.entries) {
      final cause = MySQLServerException("Duplicate entry '$secret'", errno);
      final e = mapMysqlError(cause);
      expect(e, isA<ConstraintViolationException>());
      expect((e as ConstraintViolationException).kind, kind);
      expect(e.code, '$errno');
      expect(e.cause, same(cause));
      expect(e.message, isNot(contains(secret)));
      expect(e.message, contains('$errno'));
    }
  });

  test('deadlock and lock wait timeout are retryable', () {
    for (final errno in [1213, 1205]) {
      final e = mapErrno(errno: errno, message: secret);
      expect(e, isA<TransactionException>());
      expect((e as TransactionException).retryable, isTrue);
      expect(e.message, isNot(contains(secret)));
      expect(e.code, '$errno');
    }
  });

  test('connection errnos, query errnos and unknown errnos', () {
    for (final errno in [
      1040,
      1044,
      1045,
      1049,
      1053,
      1927,
      2006,
      2013,
      4031,
    ]) {
      final e = mapErrno(errno: errno, message: secret);
      expect(e, isA<ConnectionException>());
      expect(e.message, isNot(contains(secret)));
    }
    for (final errno in [1064, 1146, 1054]) {
      final e = mapErrno(errno: errno, message: 'syntax');
      expect(e, isA<QueryException>());
      expect(e.message, 'syntax');
    }
    final other = mapErrno(errno: 9999, message: secret);
    expect(other, isA<QueryException>());
    expect(other.message, 'Query failed [9999]');
    expect(other.code, '9999');
  });

  test('non-server errors and sessionOpen', () {
    final socket = mapMysqlError(const SocketException('x'));
    expect(socket, isA<ConnectionException>());
    expect(mapMysqlError(TimeoutException('x')), isA<ConnectionException>());
    const client = MySQLClientException(secret);
    expect(mapMysqlError(client), isA<QueryException>());
    final closed = mapMysqlError(client, sessionOpen: false);
    expect(closed, isA<ConnectionException>());
    expect(closed.cause, same(client));
    expect(closed.message, isNot(contains(secret)));
    expect(mapMysqlError(StateError(secret)).message, isNot(contains(secret)));
  });

  test('with a gone session server errors are connection errors', () {
    const syntax = MySQLServerException(secret, 1064);
    final gone = mapMysqlError(syntax, sessionOpen: false);
    expect(gone, isA<ConnectionException>());
    expect(gone.code, '1064');
    expect(gone.message, isNot(contains(secret)));
    expect(gone.cause, same(syntax));
    const deadlock = MySQLServerException(secret, 1213);
    expect(
      mapMysqlError(deadlock, sessionOpen: false),
      isA<ConnectionException>(),
    );
    const unique = MySQLServerException(secret, 1062);
    expect(
      mapMysqlError(unique, sessionOpen: false),
      isA<ConstraintViolationException>(),
    );
  });
}
