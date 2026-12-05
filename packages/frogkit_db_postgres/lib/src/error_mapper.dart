import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:postgres/postgres.dart' as pg;

/// Maps a SQLSTATE to a core exception.
///
/// [message] is the driver's message. It is only used for classes 42, 08 and
/// 28; all other messages are built here from the kind, the constraint name
/// and the code, so bound values (which drivers put in `detail`) never leak.
/// The raw driver error belongs in [cause].
DatabaseException mapSqlState({
  required String code,
  required String message,
  String? constraintName,
  Object? cause,
}) {
  final kind = switch (code) {
    '23505' => ConstraintKind.unique,
    '23503' => ConstraintKind.foreignKey,
    '23502' => ConstraintKind.notNull,
    '23514' => ConstraintKind.check,
    _ when code.startsWith('23') => ConstraintKind.unknown,
    _ => null,
  };
  if (kind != null) {
    final label = switch (kind) {
      ConstraintKind.unique => 'unique',
      ConstraintKind.foreignKey => 'foreign key',
      ConstraintKind.notNull => 'not null',
      ConstraintKind.check => 'check',
      ConstraintKind.unknown => 'constraint',
    };
    final name = constraintName == null ? '' : ': $constraintName';
    return ConstraintViolationException(
      '$label violation$name',
      kind: kind,
      code: code,
      cause: cause,
    );
  }
  if (code == '40001' || code == '40P01') {
    return TransactionException(
      'Transaction conflict, retry [$code]',
      retryable: true,
      code: code,
      cause: cause,
    );
  }
  if (code.startsWith('08') || code.startsWith('28')) {
    return ConnectionException(message, code: code, cause: cause);
  }
  if (code == '57P01' || code == '57P02' || code == '57P03') {
    return ConnectionException(
      'Server unavailable [$code]',
      code: code,
      cause: cause,
    );
  }
  if (code.startsWith('42')) {
    return QueryException(message, code: code, cause: cause);
  }
  return QueryException('Query failed [$code]', code: code, cause: cause);
}

/// Maps any error thrown by the driver to a core exception.
///
/// [sessionOpen] is false when the driver session is no longer open: any
/// driver error then means the connection is gone.
DatabaseException mapPgError(Object error, {bool sessionOpen = true}) {
  if (error is pg.ServerException) {
    return mapSqlState(
      code: error.code ?? 'XX000',
      message: error.message,
      constraintName: error.constraintName,
      cause: error,
    );
  }
  // Pool acquire timeouts, socket errors and fatal or closed-connection driver
  // errors are connection problems; other driver errors (for example "Could
  // not infer type of value") are query errors.
  if (error is SocketException ||
      error is TimeoutException ||
      (error is pg.PgException &&
          (!sessionOpen ||
              error.severity == pg.Severity.fatal ||
              error.severity == pg.Severity.panic))) {
    return ConnectionException('Connection error', cause: error);
  }
  return QueryException('Query failed', cause: error);
}
