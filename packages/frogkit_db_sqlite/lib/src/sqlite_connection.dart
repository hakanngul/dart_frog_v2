import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_sqlite/src/error_mapper.dart';
import 'package:frogkit_db_sqlite/src/value_mapper.dart';
import 'package:sqlite3/sqlite3.dart' as s;

/// A SQLite connection (file-backed or in-memory) over one `sqlite3`
/// database. Statements and transactions are serialized. Calls are
/// synchronous FFI and block the isolate while a statement runs.
final class SqliteConnection extends TransactionalConnection {
  SqliteConnection._(this._db);

  final s.Database _db;

  /// Capabilities of the SQLite dialect.
  static const sqliteCapabilities = DatabaseCapabilities(
    dialect: 'sqlite',
    positionalPlaceholder: PositionalPlaceholder.questionMark,
    transactionalDdl: true,
    returning: true,
    savepoints: true,
    lastInsertId: true,
  );

  /// Opens (and creates, if missing) the database file at [path].
  ///
  /// [busyTimeout] is how long a statement waits for a lock held by another
  /// connection. Throws [ConnectionException] when the file cannot be opened
  /// or is not a database.
  static Future<SqliteConnection> open(
    String path, {
    Duration busyTimeout = const Duration(seconds: 5),
  }) async => _init(() => s.sqlite3.open(path), busyTimeout);

  /// Opens a private in-memory database.
  static Future<SqliteConnection> inMemory() async => _init(
    s.sqlite3.openInMemory,
    const Duration(seconds: 5),
  );

  static SqliteConnection _init(
    s.Database Function() openDb,
    Duration busyTimeout,
  ) {
    s.Database? db;
    try {
      final opened = openDb();
      db = opened;
      opened
        // Reads the file header, so a file that is not a database fails here.
        ..execute('PRAGMA schema_version')
        ..execute('PRAGMA foreign_keys = ON')
        ..execute('PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}');
      return SqliteConnection._(opened);
    } on Object catch (e, st) {
      db?.close();
      final mapped = mapSqliteError(e);
      Error.throwWithStackTrace(
        ConnectionException(
          'Could not open database',
          code: mapped.code,
          cause: e,
        ),
        st,
      );
    }
  }

  @override
  DatabaseCapabilities get capabilities => sqliteCapabilities;

  // Takes the write lock up front, so the busy timeout applies at BEGIN.
  @override
  String get beginSql => 'BEGIN IMMEDIATE';

  @override
  Future<QueryResult> executeOnSession(
    String sql,
    List<Object?> positional,
    Map<String, Object?> named,
  ) async {
    if (_db.autocommit) {
      // A statement such as INSERT OR ROLLBACK already ended the transaction.
      // COMMIT would silently do nothing; ROLLBACK has nothing left to undo
      // (core runs it after the error below).
      if (sql == commitSql) {
        throw TransactionException(
          'transaction rolled back by an earlier error',
        );
      }
      if (sql == rollbackSql) {
        return QueryResult(columns: const [], rows: const []);
      }
    }
    s.PreparedStatement? statement;
    try {
      statement = _db.prepare(sql);
      final params = named.isNotEmpty
          ? s.StatementParameters.named({
              for (final e in named.entries) '@${e.key}': prepareParam(e.value),
            })
          : s.StatementParameters([
              for (final v in positional) prepareParam(v),
            ]);
      final before = _totalChanges();
      final rs = statement.selectWith(params);
      return toQueryResult(
        rs,
        readOnly: statement.isReadOnly,
        changes: _totalChanges() - before,
        updatedRows: _db.updatedRows,
        lastInsertRowId: _db.lastInsertRowId,
      );
      // ignore: avoid_catching_errors
    } on ArgumentError catch (_, st) {
      // The driver's message contains the bound values; do not forward it.
      Error.throwWithStackTrace(
        ArgumentError('Parameters do not match the statement'),
        st,
      );
    } on Object catch (e, st) {
      Error.throwWithStackTrace(mapSqliteError(e), st);
    } finally {
      statement?.close();
    }
  }

  int _totalChanges() =>
      _db.select('SELECT total_changes()').first.columnAt(0) as int;

  @override
  Future<void> closeSession() async => _db.close();
}
