import 'package:frogkit_db_mysql/src/placeholder_rewriter.dart';
import 'package:test/test.dart';

void main() {
  test('rewrites names and keeps order, repeated names bind again', () {
    final (sql, values) = rewriteNamed(
      'SELECT @a, @b, @a',
      {'a': 1, 'b': null},
    );
    expect(sql, 'SELECT ?, ?, ?');
    expect(values, [1, null, 1]);
  });

  test('skips string, double-quote and backtick literals', () {
    const literals = r"SELECT '@x', 'it''s @x', 'a\' @x', "
        r'"@x", "q\" @x", `@x`, `a``@x`, ';
    const text = '$literals@x';
    final (sql, values) = rewriteNamed(text, {'x': 7});
    expect(sql, '$literals?');
    expect(values, [7]);
  });

  test('skips all comment forms and @@var', () {
    const text = 'SELECT @@version, @@a -- @x\n, # @x\n @x /* @x */ '
        '/* unterminated @x';
    final (sql, values) = rewriteNamed(text, {'x': 1});
    expect(sql, text.replaceFirst(' @x /*', ' ? /*'));
    expect(values, [1]);
  });

  test('double dash without blank is not a comment, edge cases', () {
    final (sql, values) = rewriteNamed("SELECT 1--@x, '@ ', @ , 'open @x", {
      'x': 2,
    });
    expect(sql, "SELECT 1--?, '@ ', @ , 'open @x");
    expect(values, [2]);
    expect(rewriteNamed('SELECT 1 --', {}).$1, 'SELECT 1 --');
    expect(rewriteNamed(r"SELECT 'a\", {}).$1, r"SELECT 'a\");
  });

  test('missing name throws ArgumentError without values', () {
    expect(
      () => rewriteNamed('SELECT @a, @b', {'a': 'secret'}),
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.toString(),
          'message',
          allOf(contains('b'), isNot(contains('secret'))),
        ),
      ),
    );
  });

  test('a name followed by a non-ASCII or dollar character is rejected', () {
    for (final sql in [r'SELECT @a$b', 'SELECT @aü']) {
      expect(() => rewriteNamed(sql, {'a': 1}), throwsArgumentError);
    }
  });
}
