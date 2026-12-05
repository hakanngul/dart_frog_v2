import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:sqlite3/sqlite3.dart' as s;

/// Maps a SQLite extended result code to a core exception.
///
/// [message] is the driver's message and is only used for syntax and schema
/// errors (primary code 1). Constraint, busy and connection messages are built
/// here from the kind and the code, so bound values never leak. The raw driver
/// error belongs in [cause].
DatabaseException mapResultCode({
  required int extendedCode,
  required String message,
  Object? cause,
}) {
  final code = '$extendedCode';
  final primary = extendedCode & 0xFF;
  final kind = switch (extendedCode) {
    2067 || 1555 || 2579 => ConstraintKind.unique,
    1299 => ConstraintKind.notNull,
    787 => ConstraintKind.foreignKey,
    275 => ConstraintKind.check,
    _ when primary == 19 => ConstraintKind.unknown,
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
    return ConstraintViolationException(
      '$label violation [$code]',
      kind: kind,
      code: code,
      cause: cause,
    );
  }
  switch (primary) {
    case 5 || 6:
      return TransactionException(
        'Database is busy or locked, retry [$code]',
        retryable: true,
        code: code,
        cause: cause,
      );
    case 14 || 26 || 11 || 10:
      return ConnectionException(
        'Database unavailable [$code]',
        code: code,
        cause: cause,
      );
    case 1:
      return QueryException(message, code: code, cause: cause);
  }
  return QueryException('Query failed [$code]', code: code, cause: cause);
}

/// Maps any error thrown by the driver to a core exception.
DatabaseException mapSqliteError(Object error) {
  if (error is s.SqliteException) {
    return mapResultCode(
      extendedCode: error.extendedResultCode,
      message: error.message,
      cause: error,
    );
  }
  return QueryException('Query failed', cause: error);
}
