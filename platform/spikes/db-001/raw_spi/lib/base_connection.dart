// Shared transaction/savepoint logic for the spike adapters (single driver
// connection). Subclasses implement [rawExecute] and map driver errors.
import 'spi.dart';

abstract class BaseConnection implements DatabaseConnection {
  bool _closed = false;
  int _spCounter = 0;

  Future<QueryResult> rawExecute(
      String sql, List<Object?> positional, Map<String, Object?> named);
  Future<void> rawClose();

  @override
  bool get isClosed => _closed;

  @override
  Future<QueryResult> execute(String sql,
      {List<Object?> positional = const [],
      Map<String, Object?> named = const {}}) {
    if (_closed) {
      throw ConnectionException('connection is closed');
    }
    if (positional.isNotEmpty && named.isNotEmpty) {
      throw ArgumentError('positional and named are mutually exclusive');
    }
    return rawExecute(sql, positional, named);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await rawClose();
  }

  String get beginSql => 'BEGIN';

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction tx) action) async {
    await execute(beginSql);
    final tx = _Tx(this);
    try {
      final r = await action(tx);
      await execute('COMMIT');
      return r;
    } catch (_) {
      await execute('ROLLBACK');
      rethrow;
    }
  }

  Future<T> _savepoint<T>(Future<T> Function(Transaction tx) action) async {
    if (!capabilities.savepoints) {
      throw UnsupportedFeatureException('savepoints not supported');
    }
    final name = 'sp_${_spCounter++}';
    await execute('SAVEPOINT $name');
    final tx = _Tx(this);
    try {
      final r = await action(tx);
      await execute('RELEASE SAVEPOINT $name');
      return r;
    } catch (_) {
      await execute('ROLLBACK TO SAVEPOINT $name');
      await execute('RELEASE SAVEPOINT $name');
      rethrow;
    }
  }
}

class _Tx implements Transaction {
  _Tx(this._c);
  final BaseConnection _c;

  @override
  Future<QueryResult> execute(String sql,
          {List<Object?> positional = const [],
          Map<String, Object?> named = const {}}) =>
      _c.execute(sql, positional: positional, named: named);

  @override
  Future<T> savepoint<T>(Future<T> Function(Transaction tx) action) =>
      _c._savepoint(action);
}
