import 'package:frogkit_db_core/src/query_result.dart';

/// Something that can run a parameterised SQL statement.
// ignore: one_member_abstracts
abstract interface class QueryExecutor {
  /// Runs [sql] and returns its result.
  ///
  /// At most one of [positional] and [named] may be non-empty. Values are
  /// always bound, never interpolated into [sql].
  ///
  /// Named parameters use the portable `@name` form; positional parameters use
  /// the dialect's native placeholder (see
  /// `DatabaseCapabilities.positionalPlaceholder`). Core does no SQL rewriting.
  ///
  /// Supported value types: `null`, `bool`, `int`, `double`, `String`,
  /// `DateTime` (UTC) and `Uint8List`; adapters may accept more. Adapters must
  /// normalise values they return to these types (for example `bool` and UTC
  /// `DateTime`), because drivers differ.
  Future<QueryResult> execute(
    String sql, {
    List<Object?> positional = const [],
    Map<String, Object?> named = const {},
  });
}
