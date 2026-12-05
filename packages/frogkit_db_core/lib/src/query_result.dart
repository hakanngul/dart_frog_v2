/// One result row.
final class Row {
  /// Creates a row; [values] are in the same order as [columns].
  ///
  /// Both lists are copied and unmodifiable. With duplicate column names,
  /// name lookups resolve to the first; use [valueAt] or column aliases.
  Row(List<String> columns, List<Object?> values)
      : assert(columns.length == values.length, 'columns/values length differ'),
        columns = List.unmodifiable(columns),
        _values = List.unmodifiable(values);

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

  /// The row as a map, preserving column order.
  Map<String, Object?> toMap() => {
        for (var i = 0; i < columns.length; i++) columns[i]: _values[i],
      };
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
