import 'dart:async';

import 'package:mysql_dart/exception.dart' as my;
import 'package:mysql_dart/mysql_dart.dart' as my;

import 'base_connection.dart';
import 'spi.dart';

class MysqlConnection extends BaseConnection {
  MysqlConnection._(this._c, this.dialect);
  final my.MySQLConnection _c;
  final String dialect; // 'mysql' | 'mariadb'

  static Future<MysqlConnection> open(String url, String dialect) async {
    final u = Uri.parse(url);
    try {
      final c = await my.MySQLConnection.createConnection(
        host: u.host,
        port: u.port,
        userName: u.userInfo.split(':').first,
        password: u.userInfo.split(':').last,
        databaseName: u.pathSegments.first,
        secure: false,
        allowPublicKeyRetrieval: true,
        socketTimeout: const Duration(seconds: 5),
      );
      await c.connect(timeoutMs: 5000);
      // Make DATETIME read/write UTC regardless of server zone.
      await c.execute("SET time_zone = '+00:00'");
      return MysqlConnection._(c, dialect);
    } catch (e) {
      throw mapMysqlError(e, connecting: true);
    }
  }

  @override
  DatabaseCapabilities get capabilities => DatabaseCapabilities(
        dialect: dialect,
        positionalPlaceholder: PositionalPlaceholder.questionMark,
        transactionalDdl: false,
        returning: dialect == 'mariadb', // INSERT .. RETURNING: MariaDB 10.5+
        savepoints: true,
        lastInsertId: true,
        concurrentWriters: true,
      );

  @override
  String get beginSql => 'START TRANSACTION';

  @override
  Future<QueryResult> rawExecute(String sql, List<Object?> positional,
      Map<String, Object?> named) async {
    try {
      // `@name` -> `:name` (mysql_dart named syntax). Spike: no literal-aware lexer.
      final rewritten = named.isEmpty
          ? sql
          : sql.replaceAllMapped(RegExp(r'@(\w+)'), (m) => ':${m[1]}');
      final Object? params = named.isNotEmpty
          ? named.map((k, v) => MapEntry(k, _enc(v)))
          : positional.isNotEmpty
              ? positional.map(_enc).toList()
              : null;
      final r = await _c.execute(rewritten, params);
      final cols = r.cols.map((c) => c.name).toList();
      return QueryResult(
        columns: cols,
        rows: [
          for (final row in r.rows)
            Row(cols, row.typedAssoc().values.toList())
        ],
        affectedRows: r.affectedRows.toInt(),
        lastInsertId: r.lastInsertID.toInt(),
      );
    } catch (e) {
      throw mapMysqlError(e);
    }
  }

  Object? _enc(Object? v) => v is bool ? (v ? 1 : 0) : v;

  @override
  Future<void> rawClose() => _c.close();
}

DatabaseException mapMysqlError(Object e, {bool connecting = false}) {
  if (e is my.MySQLServerException) {
    final code = '${e.errorCode}';
    final kind = switch (e.errorCode) {
      1062 || 1586 => ConstraintKind.unique,
      1048 || 1364 => ConstraintKind.notNull,
      1451 || 1452 => ConstraintKind.foreignKey,
      3819 || 4025 => ConstraintKind.check,
      _ => null,
    };
    if (kind != null) {
      return ConstraintViolationException(e.message,
          kind: kind, code: code, cause: e);
    }
    if (e.errorCode == 1213 || e.errorCode == 1205) {
      return TransactionException(e.message,
          retryable: true, code: code, cause: e);
    }
    if (connecting) return ConnectionException(e.message, code: code, cause: e);
    return QueryException(e.message, code: code, cause: e);
  }
  return ConnectionException('$e', cause: e);
}
