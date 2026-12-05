import 'dart:typed_data';

import 'package:frogkit_db_mysql/src/value_mapper.dart';
import 'package:mysql_dart/mysql_dart.dart' as my;
import 'package:mysql_dart/mysql_protocol.dart' as my;
import 'package:test/test.dart';

void main() {
  test('columnKind decides by type code and length', () {
    expect(columnKind(0x01, 1), ColumnKind.boolean);
    expect(columnKind(0x01, 4), ColumnKind.integer);
    expect(columnKind(0x08, 20), ColumnKind.integer);
    expect(columnKind(0x05, 22), ColumnKind.floating);
    expect(columnKind(0x0C, 19), ColumnKind.dateTime);
    expect(columnKind(0x07, 19), ColumnKind.dateTime);
    expect(columnKind(0xFC, 65535), ColumnKind.passthrough);
    expect(columnKind(0x04, 12), ColumnKind.float);
    expect(columnKind(0xF6, 10), ColumnKind.passthrough);
    expect(columnKind(0xF5, 0), ColumnKind.passthrough);
  });

  test('normalizeValue converts driver strings', () {
    expect(normalizeValue(null, ColumnKind.integer), isNull);
    expect(normalizeValue('1', ColumnKind.boolean), isTrue);
    expect(normalizeValue('0', ColumnKind.boolean), isFalse);
    expect(normalizeValue(1, ColumnKind.boolean), isTrue);
    expect(normalizeValue(false, ColumnKind.boolean), isFalse);
    expect(normalizeValue('42', ColumnKind.integer), 42);
    expect(normalizeValue(7, ColumnKind.integer), 7);
    expect(
      normalizeValue('18446744073709551615', ColumnKind.integer),
      BigInt.parse('18446744073709551615'),
    );
    expect(normalizeValue('1.5', ColumnKind.floating), 1.5);
    expect(normalizeValue(2, ColumnKind.floating), 2.0);
    expect(normalizeValue('1.25', ColumnKind.passthrough), '1.25');
    // TEXT columns have blob type codes: text stays text, bytes stay bytes.
    final bytes = Uint8List.fromList([1, 2]);
    expect(normalizeValue(bytes, ColumnKind.passthrough), same(bytes));
    expect(normalizeValue('Ğü 日本', ColumnKind.passthrough), 'Ğü 日本');
    // FLOAT: the binary protocol prints float32 with double precision.
    expect(normalizeValue('1.100000023841858', ColumnKind.float), 1.1);
    expect(normalizeValue('1.1', ColumnKind.float), 1.1);
    expect(normalizeValue(2, ColumnKind.float), 2.0);
  });

  test('dates become UTC from components, zero dates become null', () {
    expect(
      normalizeValue('2024-02-03 04:05:06.123456', ColumnKind.dateTime),
      DateTime.utc(2024, 2, 3, 4, 5, 6, 123, 456),
    );
    expect(
      normalizeValue('2024-02-03 04:05:06.5', ColumnKind.dateTime),
      DateTime.utc(2024, 2, 3, 4, 5, 6, 500),
    );
    expect(
      normalizeValue('2024-02-03', ColumnKind.dateTime),
      DateTime.utc(2024, 2, 3),
    );
    final local = DateTime(2024, 2, 3, 4, 5, 6, 7, 8);
    final fromDriver = normalizeValue(local, ColumnKind.dateTime)! as DateTime;
    expect(fromDriver.isUtc, isTrue);
    expect(fromDriver.hour, 4);
    expect(normalizeValue('0000-00-00', ColumnKind.dateTime), isNull);
    expect(normalizeValue('2024-00-10', ColumnKind.dateTime), isNull);
    expect(
      () => normalizeValue('garbage-2024', ColumnKind.dateTime),
      throwsA(
        isA<FormatException>().having(
          (e) => e.toString(),
          'message',
          isNot(contains('garbage')),
        ),
      ),
    );
  });

  test('prepareParam and buildQueryResult', () {
    final local = DateTime(2024, 1, 1, 12);
    expect((prepareParam(local)! as DateTime).isUtc, isTrue);
    expect(prepareParam(true), 1);
    expect(prepareParam(false), 0);
    expect(prepareParam('x'), 'x');
    expect(prepareParam(null), isNull);

    final cols = [
      my.ResultSetColumn(
        name: 'flag',
        type: my.MySQLColumnType.tinyType,
        length: 1,
      ),
      my.ResultSetColumn(
        name: 'at',
        type: my.MySQLColumnType.dateTimeType,
        length: 19,
      ),
    ];
    final r = buildQueryResult(
      cols: cols,
      rows: [
        ['1', '2024-01-01 00:00:00'],
      ],
      affectedRows: BigInt.two,
      lastInsertId: BigInt.zero,
    );
    expect(r.columns, ['flag', 'at']);
    expect(r.rows.single['flag'], isTrue);
    expect(r.rows.single['at'], DateTime.utc(2024));
    expect(r.affectedRows, 2);
    expect(r.lastInsertId, isNull);
    expect(
      buildQueryResult(
        cols: const [],
        rows: const [],
        affectedRows: BigInt.one,
        lastInsertId: BigInt.from(9),
      ).lastInsertId,
      9,
    );
  });
}
