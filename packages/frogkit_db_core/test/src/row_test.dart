import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:test/test.dart';

void main() {
  group('Row', () {
    final row = Row(['id', 'name'], [1, 'a']);

    test('reads values by column name and index', () {
      expect(row['id'], 1);
      expect(row.get<String>('name'), 'a');
      expect(row.valueAt(1), 'a');
    });

    test('throws ArgumentError for an unknown column', () {
      expect(() => row['missing'], throwsArgumentError);
    });

    test('length mismatch throws; duplicate columns: first wins', () {
      expect(() => Row(['a'], []), throwsArgumentError);
      final dup = Row(['a', 'a'], [1, 2]);
      expect(dup['a'], 1);
      expect(dup.toMap(), {'a': 1});
    });

    test('toMap preserves column order', () {
      expect(row.toMap().keys.toList(), ['id', 'name']);
      expect(row.toMap(), {'id': 1, 'name': 'a'});
    });
  });
}
