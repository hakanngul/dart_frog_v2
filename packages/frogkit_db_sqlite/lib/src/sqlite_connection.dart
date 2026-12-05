import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:frogkit_db_sqlite/src/error_mapper.dart';
import 'package:frogkit_db_sqlite/src/value_mapper.dart';
import 'package:sqlite3/sqlite3.dart' as s;

/// A SQLite connection (file-backed or in-memory) over one `sqlite3`
/// database. Statements and transactions are serialized. Calls are
/// synchronous FFI and block the isolate while a statement runs.
final class SqliteConnection extends TransactionalConnection {
  SqliteConnection._(this._db)
    : _totalChanges = _db.prepare('SELECT total_changes()', persistent: true);

  final s.Database _db;
  final s.PreparedStatement _totalChanges;

  // True between a successful BEGIN and its COMMIT or ROLLBACK.
  bool _inTx = false;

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
        ..execute('PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}')
        // Reads the file header, so a file that is not a database fails here.
        ..execute('PRAGMA schema_version')
        ..execute('PRAGMA foreign_keys = ON');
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
    if (_inTx && _db.autocommit) {
      // SQLite already rolled the transaction back (INSERT OR ROLLBACK,
      // RAISE(ROLLBACK), FULL/IOERR/NOMEM). Core's cleanup has nothing left to
      // undo; anything else would run outside a transaction, so it fails.
      if (sql == rollbackSql) _inTx = false;
      if (sql == rollbackSql ||
          sql.startsWith(_rollbackToPrefix) ||
          sql.startsWith(_releasePrefix)) {
        return QueryResult(columns: const [], rows: const []);
      }
      throw TransactionException(
        'transaction rolled back by an earlier error',
      );
    }
    s.PreparedStatement? statement;
    try {
      statement = _db.prepare(sql, checkNoTail: true);
      final params = named.isNotEmpty
          ? s.StatementParameters.named({
              for (final e in named.entries) '@${e.key}': prepareParam(e.value),
            })
          : s.StatementParameters([
              for (final v in positional) prepareParam(v),
            ]);
      final readOnly = statement.isReadOnly;
      final changesBefore = readOnly ? 0 : _readTotalChanges();
      final rowIdBefore = _db.lastInsertRowId;
      final rs = statement.selectWith(params);
      final rowId = _db.lastInsertRowId;
      final result = toQueryResult(
        rs,
        readOnly: readOnly,
        changes: readOnly ? 0 : _readTotalChanges() - changesBefore,
        updatedRows: _db.updatedRows,
        lastInsertRowId: rowId == rowIdBefore ? null : rowId,
      );
      if (sql == beginSql) _inTx = true;
      if (sql == commitSql || sql == rollbackSql) _inTx = false;
      return result;
      // ignore: avoid_catching_errors
    } on ArgumentError catch (e, st) {
      // Only `message` is forwarded: the driver's `toString` adds the bound
      // values.
      Error.throwWithStackTrace(ArgumentError('${e.message}'), st);
    } on Object catch (e, st) {
      Error.throwWithStackTrace(mapSqliteError(e), st);
    } finally {
      statement?.close();
    }
  }

  int _readTotalChanges() => _totalChanges.select().first.columnAt(0) as int;

  @override
  Future<void> closeSession() async {
    _totalChanges.close();
    _db.close();
  }

  String get _rollbackToPrefix => rollbackToSavepointSql('');

  String get _releasePrefix => releaseSavepointSql('');
}
