import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_mysql/src/error_mapper.dart';
import 'package:frogkit_db_mysql/src/placeholder_rewriter.dart';
import 'package:frogkit_db_mysql/src/value_mapper.dart';
import 'package:mysql_dart/mysql_dart.dart' as my;

/// Capabilities of the MySQL or MariaDB [dialect] (`mysql` or `mariadb`).
///
/// `returning` is false for both: MariaDB supports `INSERT ... RETURNING` and
/// `DELETE ... RETURNING` but not `UPDATE ... RETURNING`.
DatabaseCapabilities mysqlCapabilities(String dialect) => DatabaseCapabilities(
      dialect: dialect,
      positionalPlaceholder: PositionalPlaceholder.questionMark,
      savepoints: true,
      lastInsertId: true,
      concurrentWriters: true,
    );

/// Detects the dialect from `SELECT VERSION()` on [conn].
Future<String> detectDialect(my.MySQLConnection conn) async {
  final r = await conn.execute('SELECT VERSION()');
  final version = r.rows.first.colAt(0).toString();
  return version.contains('MariaDB') ? 'mariadb' : 'mysql';
}

/// Runs [sql] on a driver [conn]. `@name` is rewritten to `?` and bound as a
/// positional list (server-side prepared statement), `positional` is passed
/// unchanged, no parameters run as a plain text query. Values are always
/// bound. Driver errors are mapped to core exceptions.
Future<QueryResult> runStatement(
  my.MySQLConnection conn,
  String sql,
  List<Object?> positional,
  Map<String, Object?> named,
) async {
  if (positional.isNotEmpty && named.isNotEmpty) {
    throw ArgumentError('positional and named are mutually exclusive');
  }
  var text = sql;
  var values = positional;
  if (named.isNotEmpty) {
    (text, values) = rewriteNamed(sql, named);
  }
  try {
    final result = await conn.execute(
      text,
      values.isEmpty ? null : [for (final v in values) prepareParam(v)],
    );
    return buildQueryResult(
      cols: result.cols.toList(),
      rows: [
        for (final row in result.rows)
          [for (var i = 0; i < row.numOfColumns; i++) row.colAt(i)],
      ],
      affectedRows: result.affectedRows,
      lastInsertId: result.lastInsertID,
    );
  } on Object catch (e, st) {
    final mapped = mapMysqlError(e, sessionOpen: conn.connected);
    Error.throwWithStackTrace(mapped, st);
  }
}

/// Shared base of the single connection and a pooled session: one driver
/// connection with transaction orchestration from core.
abstract class MysqlSession extends TransactionalConnection {
  /// Creates a session of [dialect] (`mysql` or `mariadb`).
  MysqlSession(this.dialect);

  /// `mysql` or `mariadb`.
  final String dialect;

  /// The driver connection this session runs on.
  my.MySQLConnection get driver;

  bool _inTransaction = false;
  bool _rolledBack = false;

  @override
  DatabaseCapabilities get capabilities => mysqlCapabilities(dialect);

  @override
  String get beginSql => 'START TRANSACTION';

  @override
  Future<QueryResult> executeOnSession(
    String sql,
    List<Object?> positional,
    Map<String, Object?> named,
  ) async {
    if (sql == beginSql) {
      _inTransaction = true;
      _rolledBack = false;
    }
    if (_inTransaction && _rolledBack) {
      // After a deadlock (1213) the server has already rolled back the whole
      // transaction and dropped its savepoints. Savepoint control is a no-op
      // (so core does not mark the session broken), ROLLBACK runs, and every
      // other statement, COMMIT included, fails instead of autocommitting.
      if (sql.startsWith(rollbackToSavepointSql('')) ||
          sql.startsWith(releaseSavepointSql(''))) {
        return QueryResult(columns: const [], rows: const []);
      }
      if (sql != rollbackSql) {
        throw TransactionException(
          'transaction rolled back by a deadlock; retry',
          retryable: true,
          code: '1213',
        );
      }
    }
    if (sql == commitSql || sql == rollbackSql) {
      _inTransaction = false;
      _rolledBack = false;
    }
    try {
      return await runStatement(driver, sql, positional, named);
    } on DatabaseException catch (e) {
      if (_inTransaction && e.code == '1213') _rolledBack = true;
      rethrow;
    }
  }
}
