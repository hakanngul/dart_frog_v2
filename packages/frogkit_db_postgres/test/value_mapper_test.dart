import 'dart:typed_data';

import 'package:frogkit_db_postgres/src/value_mapper.dart';
import 'package:postgres/postgres.dart' as pg;
import 'package:test/test.dart';

void main() {
  test('normalizeValue and prepareParam', () {
    final local = DateTime(2024, 1, 2, 3, 4, 5);
    expect(normalizeValue(local).toString(), local.toUtc().toString());
    expect((normalizeValue(local)! as DateTime).isUtc, isTrue);
    expect((prepareParam(local)! as DateTime).isUtc, isTrue);
    final bytes = Uint8List.fromList([1, 2]);
    for (final v in <Object?>[
      null,
      true,
      1,
      1.5,
      'a',
      bytes,
      <int>[1],
    ]) {
      expect(normalizeValue(v), same(v));
      expect(prepareParam(v), same(v));
    }
  });

  test('toQueryResult', () {
    final schema = pg.ResultSchema([
      pg.ResultSchemaColumn(
        typeOid: 23,
        type: pg.Type.integer,
        columnName: 'id',
      ),
      pg.ResultSchemaColumn(typeOid: 25, type: pg.Type.text),
    ]);
    final result = pg.Result(
      rows: [
        pg.ResultRow(values: [1, 'x'], schema: schema),
        pg.ResultRow(values: [2, null], schema: schema),
      ],
      affectedRows: 2,
      schema: schema,
    );
    final r = toQueryResult(result);
    expect(r.columns, ['id', '[1]']);
    expect(r.rows.length, 2);
    expect(r.rows.first['id'], 1);
    expect(r.rows.last.valueAt(1), isNull);
    expect(r.affectedRows, 2);
    expect(r.lastInsertId, isNull);
  });
}
