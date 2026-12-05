import 'dart:async';
import 'dart:io';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:mysql_dart/exception.dart' as my;

/// Maps a MySQL/MariaDB errno to a core exception.
///
/// [message] is the driver's message. It is only used for syntax and unknown
/// table or column errors (1064, 1146, 1054); every other message is built
/// here from the kind and the code, because server messages can contain bound
/// values (for example the duplicated key) or user and host names. The raw
/// driver error belongs in [cause]. Never classifies by message text.
DatabaseException mapErrno({
  required int errno,
  required String message,
  Object? cause,
}) {
  final code = '$errno';
  final constraint = switch (errno) {
    1062 || 1586 => (ConstraintKind.unique, 'unique'),
    1048 || 1364 => (ConstraintKind.notNull, 'not null'),
    1451 || 1452 => (ConstraintKind.foreignKey, 'foreign key'),
    3819 || 4025 => (ConstraintKind.check, 'check'),
    _ => null,
  };
  if (constraint != null) {
    final (kind, label) = constraint;
    return ConstraintViolationException(
      '$label violation [$code]',
      kind: kind,
      code: code,
      cause: cause,
    );
  }
  if (errno == 1213 || errno == 1205) {
    return TransactionException(
      'Transaction conflict, retry [$code]',
      retryable: true,
      code: code,
      cause: cause,
    );
  }
  const connectionErrnos = {
    1040,
    1044,
    1045,
    1049,
    1053,
    1927,
    2006,
    2013,
    4031,
  };
  if (connectionErrnos.contains(errno)) {
    return ConnectionException(
      'Connection error [$code]',
      code: code,
      cause: cause,
    );
  }
  if (errno == 1064 || errno == 1146 || errno == 1054) {
    return QueryException(message, code: code, cause: cause);
  }
  return QueryException('Query failed [$code]', code: code, cause: cause);
}

/// Maps any error thrown by the driver to a core exception.
///
/// [sessionOpen] is false when the driver session is no longer connected: any
/// driver client error then means the connection is gone.
DatabaseException mapMysqlError(Object error, {bool sessionOpen = true}) {
  if (error is my.MySQLServerException) {
    final mapped = mapErrno(
      errno: error.errorCode,
      message: error.message,
      cause: error,
    );
    // A gone session reports whatever the server said last; only constraint
    // violations of a statement that really ran stay what they are.
    if (!sessionOpen && mapped is! ConstraintViolationException) {
      return ConnectionException(
        'Connection error [${mapped.code}]',
        code: mapped.code,
        cause: error,
      );
    }
    return mapped;
  }
  // Socket and TLS errors (all `IOException`s) and timeouts are connection
  // problems; other client errors are connection problems only when the
  // session is gone.
  if (error is IOException ||
      error is TimeoutException ||
      (error is my.MySQLClientException && !sessionOpen)) {
    return ConnectionException('Connection error', cause: error);
  }
  return QueryException('Query failed', cause: error);
}
