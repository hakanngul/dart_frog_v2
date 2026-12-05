/// One result row.
final class Row {
  /// Creates a row; [values] are in the same order as [columns].
  ///
  /// Both lists are copied and unmodifiable. Throws [ArgumentError] when their
  /// lengths differ. With duplicate column names, name lookups and [toMap]
  /// resolve to the first; use [valueAt] or column aliases.
  Row(List<String> columns, List<Object?> values)
      : columns = List.unmodifiable(columns),
        _values = List.unmodifiable(values) {
    if (columns.length != values.length) {
      throw ArgumentError('columns and values must have the same length');
    }
  }

  /// Column names in result order.
  final List<String> columns;

  final List<Object?> _values;

  /// Value of [column]. Throws [ArgumentError] for an unknown column.
  Object? operator [](String column) {
    final index = columns.indexOf(column);
    if (index < 0) {
      throw ArgumentError.value(column, 'column', 'unknown column');
    }
    return _values[index];
  }

  /// Value at [index].
  Object? valueAt(int index) => _values[index];

  /// Value of [column] cast to [T] (plain cast, no conversion).
  T get<T>(String column) => this[column] as T;

  /// The row as a map, preserving column order. For duplicate column names the
  /// first value wins, as with `row[name]`.
  Map<String, Object?> toMap() {
    final map = <String, Object?>{};
    for (var i = 0; i < columns.length; i++) {
      map.putIfAbsent(columns[i], () => _values[i]);
    }
    return map;
  }
}

/// Result of a statement.
final class QueryResult {
  /// Creates a result.
  QueryResult({
    required this.columns,
    required this.rows,
    this.affectedRows = 0,
    this.lastInsertId,
  });

  /// Column names; empty for statements without a result set.
  final List<String> columns;

  /// Result rows.
  final List<Row> rows;

  /// Number of rows changed by the statement.
  final int affectedRows;

  /// Generated id of the last insert, when the dialect reports one.
  final Object? lastInsertId;

  /// Whether there are no rows.
  bool get isEmpty => rows.isEmpty;
}
