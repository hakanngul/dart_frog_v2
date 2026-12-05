import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:postgres/postgres.dart' as pg;

/// Normalises a driver value to a core type: `DateTime` becomes UTC.
/// `bool`, `int`, `double`, `String`, `Uint8List` and `null` are already core
/// types; everything else (`numeric`, `json`, arrays, ranges) passes through.
Object? normalizeValue(Object? v) {
  if (v is DateTime) return v.toUtc();
  return v;
}

/// Prepares a bound parameter: `DateTime` becomes UTC, others are unchanged.
Object? prepareParam(Object? v) => v is DateTime ? v.toUtc() : v;

/// Converts a driver result to a [QueryResult] (`lastInsertId` stays null).
QueryResult toQueryResult(pg.Result r) {
  final columns = [
    for (final (i, c) in r.schema.columns.indexed) c.columnName ?? '[$i]',
  ];
  return QueryResult(
    columns: columns,
    rows: [
      for (final row in r)
        Row(columns, [for (final v in row) normalizeValue(v)]),
    ],
    affectedRows: r.affectedRows,
  );
}
