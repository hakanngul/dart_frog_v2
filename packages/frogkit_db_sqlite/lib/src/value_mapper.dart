import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:sqlite3/sqlite3.dart' as s;

/// Prepares a bound parameter: `bool` becomes 1/0 and `DateTime` an ISO-8601
/// UTC string. Everything else is passed to the driver unchanged.
Object? prepareParam(Object? v) => switch (v) {
  bool b => b ? 1 : 0,
  DateTime d => d.toUtc().toIso8601String(),
  _ => v,
};

/// Converts a driver result to a [QueryResult].
///
/// Values are what SQLite stores: no type information is available, so
/// nothing is normalized on read. [changes] is the `total_changes()` delta of
/// the statement (0 for read-only statements), [updatedRows] is the
/// connection's counter after it ran and [lastInsertRowId] is the rowid when
/// this statement changed it, else null.
///
/// `affectedRows` is 0 for read-only statements and for statements that
/// changed nothing (including DDL, where `updatedRows` is stale);
/// `lastInsertId` is only set when the statement changed rows and the last
/// insert rowid differs from its value before the statement.
QueryResult toQueryResult(
  s.ResultSet rs, {
  required bool readOnly,
  required int changes,
  required int updatedRows,
  required int? lastInsertRowId,
}) {
  final columns = rs.columnNames;
  final changed = !readOnly && changes > 0;
  return QueryResult(
    columns: columns,
    rows: [for (final row in rs.rows) Row(columns, row)],
    affectedRows: changed ? updatedRows : 0,
    lastInsertId: changed ? lastInsertRowId : null,
  );
}
