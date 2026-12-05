bool _isIdentChar(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F;

bool _isBlank(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

/// Rewrites `@name` parameters to `?` and returns the SQL with the values in
/// placeholder order (a repeated name yields one value per occurrence).
///
/// The scan skips single-quoted strings (`''` and backslash escapes),
/// double-quoted strings, backtick identifiers, `-- ` and `#` line comments,
/// `/* */` block comments and `@@system` variables. Throws [ArgumentError]
/// when a name is missing from [named]; the message has the name, never a
/// value.
(String, List<Object?>) rewriteNamed(String sql, Map<String, Object?> named) {
  final out = StringBuffer();
  final values = <Object?>[];
  final n = sql.length;
  var i = 0;

  // Copies a quoted run starting at [i] and returns the index after it.
  int quoted(int quote, {required bool backslash}) {
    final start = i;
    i++;
    while (i < n) {
      final c = sql.codeUnitAt(i);
      if (backslash && c == 0x5C) {
        i += 2;
      } else if (c == quote) {
        if (i + 1 < n && sql.codeUnitAt(i + 1) == quote) {
          i += 2;
        } else {
          i++;
          break;
        }
      } else {
        i++;
      }
    }
    if (i > n) i = n;
    out.write(sql.substring(start, i));
    return i;
  }

  void lineComment() {
    final start = i;
    while (i < n && sql.codeUnitAt(i) != 0x0A) {
      i++;
    }
    out.write(sql.substring(start, i));
  }

  while (i < n) {
    final c = sql.codeUnitAt(i);
    final next = i + 1 < n ? sql.codeUnitAt(i + 1) : -1;
    if (c == 0x27) {
      quoted(0x27, backslash: true);
    } else if (c == 0x22) {
      quoted(0x22, backslash: true);
    } else if (c == 0x60) {
      quoted(0x60, backslash: false);
    } else if (c == 0x23) {
      lineComment();
    } else if (c == 0x2D &&
        next == 0x2D &&
        (i + 2 >= n || _isBlank(sql.codeUnitAt(i + 2)))) {
      lineComment();
    } else if (c == 0x2F && next == 0x2A) {
      final end = sql.indexOf('*/', i + 2);
      final stop = end < 0 ? n : end + 2;
      out.write(sql.substring(i, stop));
      i = stop;
    } else if (c == 0x40 && next == 0x40) {
      out.write('@@');
      i += 2;
    } else if (c == 0x40 && next >= 0 && _isIdentChar(next)) {
      var j = i + 1;
      while (j < n && _isIdentChar(sql.codeUnitAt(j))) {
        j++;
      }
      // `@name$x` or `@nameü` would be a different identifier in MySQL.
      if (j < n) {
        final after = sql.codeUnitAt(j);
        if (after > 0x7F || after == 0x24) {
          throw ArgumentError(
            'Parameter name must be followed by a non-identifier character',
          );
        }
      }
      final name = sql.substring(i + 1, j);
      if (!named.containsKey(name)) {
        throw ArgumentError.value(name, 'named', 'missing parameter');
      }
      values.add(named[name]);
      out.write('?');
      i = j;
    } else {
      out.writeCharCode(c);
      i++;
    }
  }
  return (out.toString(), values);
}
