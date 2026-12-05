import 'dart:typed_data';

import 'package:frogkit_db_core/frogkit_db_core.dart';
import 'package:mysql_dart/mysql_dart.dart' as my;

/// How a result column is normalized.
enum ColumnKind {
  /// `TINYINT(1)` becomes `bool`.
  boolean,

  /// Integer types become `int`.
  integer,

  /// `FLOAT` and `DOUBLE` become `double`.
  floating,

  /// `DATE`, `DATETIME` and `TIMESTAMP` become a UTC `DateTime`.
  dateTime,

  /// Binary and blob columns stay `Uint8List`.
  bytes,

  /// `DECIMAL`, `JSON`, text and everything else pass through.
  passthrough,
}

// MySQL protocol column type codes.
const _typeTiny = 0x01;
const _typeShort = 0x02;
const _typeLong = 0x03;
const _typeFloat = 0x04;
const _typeDouble = 0x05;
const _typeTimestamp = 0x07;
const _typeLongLong = 0x08;
const _typeInt24 = 0x09;
const _typeDate = 0x0A;
const _typeDateTime = 0x0C;
const _typeYear = 0x0D;
const _typeTimestamp2 = 0x11;
const _typeDateTime2 = 0x12;
const _typeTinyBlob = 0xF9;
const _typeMediumBlob = 0xFA;
const _typeLongBlob = 0xFB;
const _typeBlob = 0xFC;

/// Decides how a column of protocol type code [type] and display [length] is
/// normalized. `TINYINT(1)` (length 1) is the boolean convention.
ColumnKind columnKind(int type, int length) => switch (type) {
      _typeTiny when length == 1 => ColumnKind.boolean,
      _typeTiny ||
      _typeShort ||
      _typeLong ||
      _typeLongLong ||
      _typeInt24 ||
      _typeYear =>
        ColumnKind.integer,
      _typeFloat || _typeDouble => ColumnKind.floating,
      _typeDate ||
      _typeDateTime ||
      _typeDateTime2 ||
      _typeTimestamp ||
      _typeTimestamp2 =>
        ColumnKind.dateTime,
      _typeTinyBlob ||
      _typeMediumBlob ||
      _typeLongBlob ||
      _typeBlob =>
        ColumnKind.bytes,
      _ => ColumnKind.passthrough,
    };

final _dateTimePattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?: (\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?)?$',
);

DateTime? _parseUtc(Object value) {
  if (value is DateTime) {
    return DateTime.utc(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
      value.second,
      value.millisecond,
      value.microsecond,
    );
  }
  final m = _dateTimePattern.firstMatch(value.toString());
  if (m == null) return null;
  int part(int group) => int.parse(m.group(group) ?? '0');
  final year = part(1);
  final month = part(2);
  final day = part(3);
  // Zero dates (`0000-00-00`) cannot be a DateTime.
  if (year == 0 || month == 0 || day == 0) return null;
  final fraction = (m.group(7) ?? '').padRight(6, '0');
  final micros = int.parse(fraction);
  return DateTime.utc(
    year,
    month,
    day,
    part(4),
    part(5),
    part(6),
    micros ~/ 1000,
    micros % 1000,
  );
}

/// Normalizes a raw driver value of a column of [kind].
///
/// The driver returns text-protocol and binary-protocol values as strings (or
/// `Uint8List` for blobs), so the result is the same for both. A `BIGINT
/// UNSIGNED` above 2^63 - 1 stays a `BigInt`; a zero date becomes `null`.
Object? normalizeValue(Object? value, ColumnKind kind) {
  if (value == null) return null;
  switch (kind) {
    case ColumnKind.boolean:
      if (value is bool) return value;
      if (value is num) return value != 0;
      return int.parse(value.toString()) != 0;
    case ColumnKind.integer:
      if (value is int) return value;
      final text = value.toString();
      return int.tryParse(text) ?? BigInt.parse(text);
    case ColumnKind.floating:
      if (value is num) return value.toDouble();
      return double.parse(value.toString());
    case ColumnKind.dateTime:
      return _parseUtc(value);
    case ColumnKind.bytes:
      return value is Uint8List
          ? value
          : Uint8List.fromList(
              value.toString().codeUnits,
            );
    case ColumnKind.passthrough:
      return value;
  }
}

/// Prepares a bound parameter: `DateTime` becomes UTC, `bool` becomes 1 or 0,
/// others are unchanged.
Object? prepareParam(Object? v) {
  if (v is DateTime) return v.toUtc();
  if (v is bool) return v ? 1 : 0;
  return v;
}

/// Builds a [QueryResult] from driver columns and raw row values.
///
/// [lastInsertId] is the driver's `lastInsertID`; 0 becomes `null`.
QueryResult buildQueryResult({
  required List<my.ResultSetColumn> cols,
  required Iterable<List<Object?>> rows,
  required BigInt affectedRows,
  required BigInt lastInsertId,
}) {
  final names = [for (final c in cols) c.name];
  final kinds = [for (final c in cols) columnKind(c.type.intVal, c.length)];
  return QueryResult(
    columns: names,
    rows: [
      for (final row in rows)
        Row(names, [
          for (final (i, v) in row.indexed) normalizeValue(v, kinds[i]),
        ]),
    ],
    affectedRows: affectedRows.toInt(),
    lastInsertId: lastInsertId == BigInt.zero ? null : lastInsertId.toInt(),
  );
}
