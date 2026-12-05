import 'dart:typed_data';

import 'package:frogkit_db_sqlite/src/value_mapper.dart';
import 'package:sqlite3/sqlite3.dart' as s;
import 'package:test/test.dart';

void main() {
  group('prepareParam', () {
    test('normalizes bool and DateTime, passes the rest through', () {
      expect(prepareParam(true), 1);
      expect(prepareParam(false), 0);
      final local = DateTime(2026, 12, 5, 10, 30);
      expect(prepareParam(local), local.toUtc().toIso8601String());
      expect(
        prepareParam(DateTime.utc(2026, 12, 5)),
        '2026-12-05T00:00:00.000Z',
      );
      final blob = Uint8List.fromList([1, 2]);
      expect(prepareParam(blob), same(blob));
      expect(prepareParam(null), isNull);
      expect(prepareParam('a'), 'a');
      expect(prepareParam(1.5), 1.5);
    });
  });

  group('toQueryResult', () {
    final rs = s.ResultSet(
      ['a', 'b'],
      [null, null],
      [
        [1, 'x'],
      ],
    );

    test('fills rows and counters when the statement changed rows', () {
      final r = toQueryResult(
        rs,
        readOnly: false,
        changes: 2,
        updatedRows: 2,
        lastInsertRowId: 7,
      );
      expect(r.columns, ['a', 'b']);
      expect(r.rows.single['b'], 'x');
      expect(r.affectedRows, 2);
      expect(r.lastInsertId, 7);
    });

    test(
      'counters are 0 / null when nothing changed or the rowid is unchanged',
      () {
        for (final (readOnly, changes, rowId) in [
          (true, 3, 9),
          (false, 0, 9),
          (false, 2, null),
        ]) {
          final r = toQueryResult(
            rs,
            readOnly: readOnly,
            changes: changes,
            updatedRows: 5,
            lastInsertRowId: rowId,
          );
          expect(r.affectedRows, changes == 2 ? 5 : 0);
          expect(r.lastInsertId, isNull);
        }
      },
    );
  });
}
