import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart' as s;

import 'base_connection.dart';
import 'spi.dart';

class SqliteConnection extends BaseConnection {
  SqliteConnection._(this._db);
  final s.Database _db;

  /// [path] may be `:memory:`.
  static SqliteConnection open(String path) {
    try {
      return SqliteConnection._(
          path == ':memory:' ? s.sqlite3.openInMemory() : s.sqlite3.open(path));
    } catch (e) {
      throw mapSqliteError(e);
    }
  }

  @override
  DatabaseCapabilities get capabilities => const DatabaseCapabilities(
        dialect: 'sqlite',
        positionalPlaceholder: PositionalPlaceholder.questionMark,
        transactionalDdl: true,
        returning: true,
        savepoints: true,
        lastInsertId: true,
        concurrentWriters: false,
      );

  Object? _enc(Object? v) => switch (v) {
        bool b => b ? 1 : 0,
        DateTime d => d.toUtc().toIso8601String(),
        _ => v,
      };

  @override
  Future<QueryResult> rawExecute(String sql, List<Object?> positional,
      Map<String, Object?> named) async {
    s.PreparedStatement? st;
    try {
      st = _db.prepare(sql);
      final params = named.isNotEmpty
          ? s.StatementParameters.named(
              {for (final e in named.entries) '@${e.key}': _enc(e.value)})
          : s.StatementParameters(positional.map(_enc).toList());
      final rs = st.selectWith(params);
      final cols = rs.columnNames;
      return QueryResult(
        columns: cols,
        rows: [
          for (final r in rs.rows)
            Row(cols, [for (final v in r) v is Uint8List ? v : v])
        ],
        affectedRows: _db.updatedRows,
        lastInsertId: _db.lastInsertRowId,
      );
    } catch (e) {
      throw mapSqliteError(e);
    } finally {
      st?.close();
    }
  }

  @override
  Future<void> rawClose() async => _db.close();
}

DatabaseException mapSqliteError(Object e) {
  if (e is s.SqliteException) {
    final code = '${e.extendedResultCode}';
    final kind = switch (e.extendedResultCode) {
      2067 || 1555 => ConstraintKind.unique, // CONSTRAINT_UNIQUE / PRIMARYKEY
      1299 => ConstraintKind.notNull,
      787 => ConstraintKind.foreignKey,
      275 => ConstraintKind.check,
      _ => e.resultCode == 19 ? ConstraintKind.unknown : null,
    };
    if (kind != null) {
      return ConstraintViolationException(e.message,
          kind: kind, code: code, cause: e);
    }
    if (e.resultCode == 14) {
      return ConnectionException(e.message, code: code, cause: e);
    }
    if (e.resultCode == 5 || e.resultCode == 6) {
      return TransactionException(e.message,
          retryable: true, code: code, cause: e);
    }
    return QueryException(e.message, code: code, cause: e);
  }
  return QueryException('$e', cause: e);
}
