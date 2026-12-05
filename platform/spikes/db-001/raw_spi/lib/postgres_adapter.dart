import 'package:postgres/postgres.dart' as pg;

import 'base_connection.dart';
import 'spi.dart';

class PostgresConnection extends BaseConnection {
  PostgresConnection._(this._c);
  final pg.Connection _c;

  static Future<PostgresConnection> open(String url) async {
    final u = Uri.parse(url);
    try {
      final c = await pg.Connection.open(
        pg.Endpoint(
          host: u.host,
          port: u.port,
          database: u.pathSegments.first,
          username: u.userInfo.split(':').first,
          password: u.userInfo.split(':').last,
        ),
        settings: const pg.ConnectionSettings(sslMode: pg.SslMode.disable),
      );
      return PostgresConnection._(c);
    } catch (e) {
      throw mapPgError(e);
    }
  }

  @override
  DatabaseCapabilities get capabilities => const DatabaseCapabilities(
        dialect: 'postgres',
        positionalPlaceholder: PositionalPlaceholder.dollarNumbered,
        transactionalDdl: true,
        returning: true,
        savepoints: true,
        lastInsertId: false,
        concurrentWriters: true,
      );

  @override
  Future<QueryResult> rawExecute(String sql, List<Object?> positional,
      Map<String, Object?> named) async {
    try {
      final r = named.isNotEmpty
          ? await _c.execute(pg.Sql.named(sql), parameters: named)
          : positional.isNotEmpty
              ? await _c.execute(sql, parameters: positional)
              : await _c.execute(sql, ignoreRows: false);
      final cols = r.schema.columns.map((c) => c.columnName ?? '?').toList();
      return QueryResult(
        columns: cols,
        rows: [for (final row in r) Row(cols, row.toList())],
        affectedRows: r.affectedRows,
      );
    } catch (e) {
      throw mapPgError(e);
    }
  }

  @override
  Future<void> rawClose() => _c.close();
}

DatabaseException mapPgError(Object e) {
  if (e is pg.ServerException) {
    final code = e.code;
    ConstraintKind? kind = switch (code) {
      '23505' => ConstraintKind.unique,
      '23502' => ConstraintKind.notNull,
      '23503' => ConstraintKind.foreignKey,
      '23514' => ConstraintKind.check,
      _ => null,
    };
    if (kind != null) {
      return ConstraintViolationException(e.message,
          kind: kind, code: code, cause: e);
    }
    if (code == '40001' || code == '40P01') {
      return TransactionException(e.message,
          retryable: true, code: code, cause: e);
    }
    return QueryException(e.message, code: code, cause: e);
  }
  return ConnectionException('$e', cause: e);
}
