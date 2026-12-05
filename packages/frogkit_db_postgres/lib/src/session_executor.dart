import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_postgres/src/error_mapper.dart';
import 'package:frogkit_db_postgres/src/value_mapper.dart';
import 'package:postgres/postgres.dart' as pg;

/// Capabilities of the PostgreSQL dialect (connection and pool).
const postgresCapabilities = DatabaseCapabilities(
  dialect: 'postgres',
  positionalPlaceholder: PositionalPlaceholder.dollarNumbered,
  transactionalDdl: true,
  returning: true,
  savepoints: true,
  concurrentWriters: true,
);

/// Runs [sql] on a driver [session]: `@name` through `Sql.named`, positional
/// `$n` as is, values always bound. Driver errors are mapped to core
/// exceptions.
Future<QueryResult> runStatement(
  pg.Session session,
  String sql,
  List<Object?> positional,
  Map<String, Object?> named,
) async {
  if (positional.isNotEmpty && named.isNotEmpty) {
    throw ArgumentError('positional and named are mutually exclusive');
  }
  try {
    final pg.Result result;
    if (named.isNotEmpty) {
      result = await session.execute(
        pg.Sql.named(sql),
        parameters: {
          for (final e in named.entries) e.key: prepareParam(e.value),
        },
      );
    } else if (positional.isNotEmpty) {
      result = await session.execute(
        sql,
        parameters: [for (final v in positional) prepareParam(v)],
      );
    } else {
      result = await session.execute(sql);
    }
    return toQueryResult(result);
  } on Object catch (e, st) {
    Error.throwWithStackTrace(mapPgError(e), st);
  }
}
