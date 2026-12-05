import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

void main() {
  group('QueryResult', () {
    test('exposes columns, rows, affectedRows and lastInsertId', () {
      final rows = [
        Row(['id'], [1]),
      ];
      final result = QueryResult(
        columns: ['id'],
        rows: rows,
        affectedRows: 1,
        lastInsertId: 7,
      );
      expect(result.columns, ['id']);
      expect(result.rows, rows);
      expect(result.affectedRows, 1);
      expect(result.lastInsertId, 7);
      expect(result.isEmpty, isFalse);
    });

    test('isEmpty is true without rows and defaults are set', () {
      final result = QueryResult(columns: [], rows: []);
      expect(result.isEmpty, isTrue);
      expect(result.affectedRows, 0);
      expect(result.lastInsertId, isNull);
    });
  });
}
